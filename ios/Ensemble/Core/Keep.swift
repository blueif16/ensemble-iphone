import CryptoKit
import Foundation
import Synchronization

// What stays on the phone, in two places on purpose:
// - what the person typed is a file each, written before the next letter can be typed, so an app that is killed or a phone that locks can't take it;
// - what the computers showed last (and its small pictures) is written behind that, to be read without a connection. That part ends by itself: a
//   phone that was lost or removed may never hear from the computers again.
// iOS keeps both sealed until the phone was unlocked once after it started, and out of the backup.

nonisolated private let sealed: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
nonisolated private let DAY = 24 * 3600e3

/// A key is a file's name by its digest: it may be a path of any length.
nonisolated private func fileName(_ key: String) -> String { SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined() }

/// Whose a key is: it names the computer before the thing that is on it, as Far.swift does, or after a list of its own: `inbox@DEVICE`
nonisolated private func placeIn(_ key: String) -> String {
    guard let cut = key.firstIndex(where: { $0 == ":" || $0 == "@" }) else { return "" }
    let rest = String(key[key.index(after: cut)...])
    return Far.placeOf(rest + "/")
}

/// What the person typed, and small choices of the app
final class Typed {
    private let folder: URL
    private var all: [String: JSON] = [:]
    /// Not all of it could be read
    private(set) var isClosed = false

    init(_ folder: URL) {
        self.folder = folder
        read()
    }

    func read() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        isClosed = files == nil
        for file in files ?? [] {
            guard let data = try? Data(contentsOf: file) else {
                isClosed = true
                continue
            }
            guard let v = JSON(data: data), let key = v["key"]?.string, let its = v["is"] else { continue }
            all[key] = its
        }
    }

    subscript(_ key: String) -> JSON? { all[key] }

    /// Nothing, an empty word or an empty list removes it. When it can't be written it is in memory still.
    func set(_ key: String, _ value: JSON?) {
        let empty = value == nil || value == .null || value == .string("") || value == .list([])
        let file = folder.appending(path: fileName(key))
        all[key] = empty ? nil : value
        if empty { try? FileManager.default.removeItem(at: file) } else { try? JSON.object(["key": .string(key), "is": value!]).data.write(to: file, options: sealed) }
    }

    func keys(_ prefix: String) -> [String] { all.keys.filter { $0.hasPrefix(prefix) } }
}

/// What the computers showed last. One after the other, so what was given last is what stays.
nonisolated final class Seen: Sendable {
    private let folder: URL
    private let queue = DispatchQueue(label: "seen", qos: .utility)
    /// So many bytes of pictures stay, more or less a tenth
    private let most: Int
    /// The pictures that came since it was looked how many there are, in bytes
    private let new = Mutex(0)
    /// Picture -> when somebody looked at it last, since the app was opened
    private let looked = Mutex<[String: Double]>([:])

    init(_ folder: URL, pictures most: Int) { (self.folder, self.most) = (folder, most) }

    private func place(_ key: String) -> URL {
        let place = placeIn(key)
        return folder.appending(path: place.isEmpty ? "none" : place)
    }
    private func file(_ key: String) -> URL { place(key).appending(path: name(key)) }
    private func name(_ key: String) -> String { fileName(key) + (key.hasPrefix("picture:") ? ".picture" : "") }

    func get(_ key: String) async -> Data? {
        await withCheckedContinuation { back in
            queue.async(qos: .userInitiated, flags: .enforceQoS) { back.resume(returning: try? Data(contentsOf: self.file(key))) }
        }
    }

    /// `at`: when it came from there, in milliseconds. `make` is called behind the main actor.
    func set(_ key: String, at: Double, _ make: @escaping @Sendable () -> Data?) {
        queue.async {
            let file = self.file(key)
            guard let data = make() else { return }
            try? FileManager.default.createDirectory(at: self.place(key), withIntermediateDirectories: true)
            try? data.write(to: file, options: sealed)
            self.stamp(file, at)
            guard file.pathExtension == "picture" else { return }
            let isMuch = self.new.withLock { new in
                new += data.count
                return new > self.most / 10
            }
            if isMuch { self.trim() }
        }
    }

    /// It is still the computer's.
    func touch(_ key: String, at: Double) { queue.async { self.stamp(self.file(key), at) } }

    /// Somebody looks at this picture now.
    func look(_ key: String) { looked.withLock { $0[key] = milliseconds() } }

    private func stamp(_ file: URL, _ at: Double) {
        try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: at / 1000)], ofItemAtPath: file.path)
    }

    func clear() { queue.async { try? FileManager.default.removeItem(at: self.folder) } }

    /// Takes out what is `old`, and pictures that are too many.
    func sweep(_ old: @escaping @Sendable (Double) -> Bool) {
        queue.async {
            for x in self.files() where old(x.at) { try? FileManager.default.removeItem(at: x.file) }
            self.trim()
        }
    }

    /// All that is there, with when it came
    private func files() -> [(file: URL, at: Double, size: Int)] {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey]
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys))
        var all: [(file: URL, at: Double, size: Int)] = []
        while let file = files?.nextObject() as? URL {
            guard let its = try? file.resourceValues(forKeys: keys), its.isRegularFile == true, let at = its.contentModificationDate else { continue }
            all.append((file, at.timeIntervalSince1970 * 1000, its.fileSize ?? 0))
        }
        return all
    }

    /// Of too many pictures those go that nobody has looked at for the longest time; one that wasn't looked at since the app was opened counts from when it
    /// came. What is on the screen was looked at last, so all others go before it.
    private func trim() {
        new.withLock { $0 = 0 }
        let looked = Dictionary(looked.withLock { $0 }.map { (name($0), $1) }) { max($0, $1) }
        var all = files().filter { $0.file.pathExtension == "picture" }
        for i in all.indices { all[i].at = max(all[i].at, looked[all[i].file.lastPathComponent] ?? 0) }
        var size = all.reduce(0) { $0 + $1.size }
        for x in all.sorted(by: { $0.at < $1.at }).dropLast() where size > most {
            try? FileManager.default.removeItem(at: x.file)
            size -= x.size
        }
    }

    /// Only what these computers showed stays.
    func only(_ ids: [String]) {
        queue.async {
            for place in (try? FileManager.default.contentsOfDirectory(at: self.folder, includingPropertiesForKeys: nil)) ?? [] where !ids.contains(place.lastPathComponent) {
                try? FileManager.default.removeItem(at: place)
            }
        }
    }

    /// Comes back when all that was given is on the disk.
    func settled() async { await withCheckedContinuation { back in queue.async { back.resume() } } }
}

/// How long what the computers showed stays here, counted from when it last came from there, or that nothing of it is kept at all; and small things
/// of the app's own.
@Observable
final class Keep {
    static let choices = [1, 7, 30]
    /// How many bytes of pictures stay on the phone. A trial takes less.
    static var pictures = 300 << 20
    private(set) var days = 7
    private(set) var none = false

    let folder: URL
    @ObservationIgnored let typed: Typed
    @ObservationIgnored let seen: Seen
    // Small things from the computers that a screen needs at once. They end with the rest of it.
    @ObservationIgnored private var now: [String: JSON] = [:]
    private var looked = 0

    init(_ folder: URL) {
        self.folder = folder
        typed = Typed(folder.appending(path: "typed"))
        seen = Seen(folder.appending(path: "seen"), pictures: Self.pictures)
        begin()
        if !typed.isClosed { sweep() } // else nobody knows yet for how long it is to stay
    }

    private func begin() {
        var place = folder
        var its = URLResourceValues()
        its.isExcludedFromBackup = true
        try? place.setResourceValues(its)
        days = typed["keep"]?["days"]?.int ?? 7
        none = typed["keep"]?["none"]?.bool ?? false
    }

    /// iOS may start the app by itself after a restart, before the phone was unlocked, when none of its files can be read. Then they are read when the person
    /// opens it. Whether that was so now
    func readAgain() -> Bool {
        if !typed.isClosed { return false }
        typed.read()
        begin()
        sweep()
        return true
    }

    /// Whether the app has never been opened here before: its folder is there and has no mark. Nothing while the folder can't be read.
    var isNew: Bool? { (try? FileManager.default.contentsOfDirectory(atPath: folder.path)).map { !$0.contains("mark") } }

    /// Whether it could be written. Like all the rest it can't be before the phone was unlocked, so not while the Keychain is still closed either
    func mark() -> Bool { (try? Data("1".utf8).write(to: folder.appending(path: "mark"), options: sealed)) != nil }

    func set(days: Int) { set(days, none) }
    func set(none: Bool) { set(days, none) }

    private func set(_ days: Int, _ none: Bool) {
        (self.days, self.none) = (days, none)
        typed.set("keep", ["days": JSON.number(Double(days)), "none": .bool(none)])
        sweep()
    }

    /// A time that lies ahead is as wrong as one long gone: the phone's clock was turned back
    func old(_ at: Double) -> Bool { Self.old(at, days) }
    private nonisolated static func old(_ at: Double, _ days: Int) -> Bool { !(abs(milliseconds() - at) <= Double(days) * DAY) }

    /// An app that isn't opened can delete nothing, so it happens before anything is read.
    func sweep() {
        for k in typed.keys("seen:") where none || old(typed[k]?["at"]?.number ?? 0) { typed.set(k, nil) }
        if none { return seen.clear() }
        let days = days
        seen.sweep { Self.old($0, days) }
    }

    /// Nothing the computers had shown stays.
    func clear() {
        now = [:]
        for k in typed.keys("seen:") { typed.set(k, nil) }
        seen.clear()
        looked += 1
    }

    /// Only what these computers showed stays.
    func only(_ ids: [String]) {
        for k in typed.keys("seen:") where !ids.contains(placeIn(String(k.dropFirst(5)))) { typed.set(k, nil) }
        for k in now.keys where !ids.contains(placeIn(k)) { now[k] = nil }
        seen.only(ids)
    }

    /// A small thing from a computer
    func told(_ key: String) -> JSON? { now[key] ?? typed["seen:\(key)"].flatMap { old($0["at"]?.number ?? 0) ? nil : $0["is"] } }

    func tell(_ key: String, _ value: JSON, at: Double = milliseconds()) {
        now[key] = value
        if !none { typed.set("seen:\(key)", ["is": value, "at": .number(at)]) }
    }

    /// What a computer showed last, with what it is made of
    func shown<T: Decodable & Sendable>(_ key: String, as kind: T.Type) async -> T? { none ? nil : await Self.read(seen, key, kind) }
    @concurrent private nonisolated static func read<T: Decodable & Sendable>(_ seen: Seen, _ key: String, _ kind: T.Type) async -> T? {
        await seen.get(key).flatMap { try? PropertyListDecoder().decode(kind, from: $0) }
    }

    func show(_ key: String, at: Double, _ value: some Encodable & Sendable) {
        if none { return }
        seen.set(key, at: at) {
            let writer = PropertyListEncoder()
            writer.outputFormat = .binary
            return try? writer.encode(value)
        }
    }

    /// What the person typed and small choices, on the disk before the next letter can be typed: `draft:CHAT`, `draft:new`, `draft:WORKFLOW`,
    /// `answer:QUESTION`, `review:ID`, `view:projects`, `tip`. `nil`, an empty word or an empty list removes it.
    subscript(typed key: String) -> JSON? {
        get { typed[key] }
        set { typed.set(key, newValue) }
    }

    /// The computer that was just connected, until it is settled whether this phone may ring. A page is there for as long, so this alone is seen when it changes
    var tip: String? {
        get {
            _ = looked
            return typed["tip"]?.string
        }
        set {
            typed.set("tip", newValue.map(JSON.string))
            looked += 1
        }
    }

    /// The draft of a step that was watched or looked at last: Approve is the main button from then on
    func watched(_ chat: String, _ step: String) -> String? {
        _ = looked
        return told("watched:\(chat)/\(step)")?.string
    }

    func watched(_ chat: String, _ step: String, _ version: String) {
        if watched(chat, step) == version { return }
        tell("watched:\(chat)/\(step)", .string(version))
        looked += 1
    }
}
