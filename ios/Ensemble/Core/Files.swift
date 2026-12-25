import CryptoKit
import Foundation

/// Pictures, films and texts of the computers. A picture comes whole and stays on the phone; a film is read in pieces, by the player. While its computer
/// is off, what waits for the person's review comes out of the cloud (Cloud.swift). As phone/files.js.
@Observable
final class Files {
    nonisolated enum Size: String, Sendable { case small, full }
    /// What was asked for. `version`: the SHA-256 of the file, when this is the file itself and not a smaller picture of it
    nonisolated struct Got: Sendable {
        var bytes: Data
        var version: String?
    }
    private final class Held {
        let its: Got
        init(_ its: Got) { self.its = its }
    }

    @ObservationIgnored weak var phone: Phone! { didSet { cloud = Cloud(phone.bell) } }
    @ObservationIgnored private(set) var cloud: Cloud!
    /// Pictures on their way, so that two views of one ask once
    @ObservationIgnored private var coming: [String: Task<Got, any Error>] = [:]
    @ObservationIgnored private let pictures: NSCache<NSString, Held> = {
        let its = NSCache<NSString, Held>()
        its.totalCostLimit = 24 << 20
        return its
    }()
    /// Chat -> the connection it was asked in, what is under review there
    @ObservationIgnored private var known: [String: String] = [:]
    /// Files that weren't to be had because nobody was there -> how often the bell had rung when they were asked for
    @ObservationIgnored private var tried: [String: Int] = [:]
    #if DEBUG
    /// For Phone.sample: what stands for a picture or a text
    @ObservationIgnored var drawn: ((String) -> Data?)?
    #endif

    /// What stays of a picture. `file`: as the computer names its content; `copy`: as it lies in the cloud
    private nonisolated struct Kept: Codable, Sendable {
        var file: String?
        var copy: String?
        var bytes: Data
    }

    /// A picture as its file's bytes: ImageIO makes the picture at the size it is shown. `small` is what a phone needs to show it. `path` may be a
    /// film's with `#t=6.6`: the picture at that second. Throws `Refused`: `away` or `lost` when its computer is off and the cloud hasn't got it
    /// (`whenThere` comes back when that has changed); anything else means that it can't be had.
    func picture(_ chat: String, _ path: String, _ size: Size = .small) async throws -> Got {
        let key = "picture:\(chat)|\(path)|\(size.rawValue)"
        phone.keep.seen.look(key)
        if let had = pictures.object(forKey: key as NSString) { return had.its }
        #if DEBUG
        if let drawn { return try Self.got(drawn(path), size) }
        #endif
        let task = coming[key] ?? Task { try await trying(chat, path) { try await load(key, chat, path, size) } }
        coming[key] = task
        defer { if coming[key] == task { coming[key] = nil } }
        let its = try await task.value
        pictures.setObject(Held(its), forKey: key as NSString, cost: its.bytes.count)
        return its
    }

    #if DEBUG
    private static func got(_ drawn: Data?, _ size: Size) throws -> Got {
        guard let drawn else { throw Refused(code: "gone") }
        return Got(bytes: drawn, version: size == .full ? SHA256.hash(data: drawn).map { String(format: "%02x", $0) }.joined() : nil)
    }
    #endif

    private func load(_ key: String, _ chat: String, _ path: String, _ size: Size) async throws -> Got {
        // What lies in the cloud for a phone is the smaller one, also where the full one was asked for
        nonisolated func got(_ kept: Kept) -> Got { Got(bytes: kept.bytes, version: size == .full ? kept.file.map(Far.bare) : nil) }
        let kept = await phone.keep.shown(key, as: Kept.self)
        let live = phone.whose(chat).live
        if !live, let copy = cloud.small(chat, path), kept?.copy != copy.told.lies.file, kept == nil || !path.contains("#t=") {
            do {
                let its = Kept(copy: copy.told.lies.file, bytes: try await copy.whole())
                keep(key, its)
                return got(its)
            } catch {
                if kept == nil { throw (error as? Refused)?.code == "damaged" ? error : Refused(code: "away") }
            }
        }
        if !live, let kept { return got(kept) }
        let f = try await open(chat, path, size)
        if let kept, kept.file == f.file, kept.bytes.count == f.bytes {
            phone.keep.seen.touch(key, at: milliseconds())
            return got(kept)
        }
        let its = Kept(file: f.file, bytes: try await whole(f))
        keep(key, its)
        return got(its)
    }

    private func keep(_ key: String, _ its: Kept) { phone.keep.show(key, at: milliseconds(), its) }

    /// What `file.open` says of it. Asked once in each conversation
    fileprivate func open(_ chat: String, _ path: String, _ size: Size = .full) async throws -> OpenedFile {
        let c = phone.whose(chat)
        let key = "\(chat)|\(path)|\(size.rawValue)"
        let task = c.files[key] ?? Task {
            // The computer reads all of a file before it answers, and a film may be long
            let ok = try await phone.ask("file.open", ["chat": .string(chat), "path": .string(path), "size": .string(size.rawValue)], of: c, id: UUID().uuidString.lowercased())
            guard let f = OpenedFile(ok) else { throw Refused(code: "failed") }
            return f
        }
        c.files[key] = task
        do { return try await task.value } catch {
            if c.files[key] == task { c.files[key] = nil }
            throw error
        }
    }

    private func whole(_ f: OpenedFile) async throws -> Data {
        var all = Data(capacity: f.bytes)
        let c = phone.whose(f.file)
        try await Pieces.each(0, f.bytes, { try await c.read(f.file, $0, $1) }, { all += $0 })
        return all
    }

    private func trying<Its: Sendable>(_ chat: String, _ path: String, _ act: @MainActor () async throws -> Its) async throws -> Its {
        let began = phone.bell.rings
        do { return try await act() } catch let e as Refused {
            if e.code == "away" || e.code == "lost" { tried["\(chat)|\(path)"] = began }
            throw e
        }
    }

    /// All of a text: the computer's, or its copy while that is away. And its SHA-256
    func text(_ chat: String, _ path: String) async throws -> (words: String, version: String?) {
        #if DEBUG
        if let drawn {
            let its = try Self.got(drawn(path), .full)
            return (String(decoding: its.bytes, as: UTF8.self), its.version)
        }
        #endif
        let its = try await trying(chat, path) {
            if !phone.whose(chat).live, let copy = cloud.copy(chat, path) { return Got(bytes: try await copy.whole(), version: Step.some(copy.told.sha256)) }
            let f = try await open(chat, path)
            return Got(bytes: try await whole(f), version: Far.bare(f.file))
        }
        return (String(decoding: its.bytes.starts(with: [0xef, 0xbb, 0xbf]) ? its.bytes.dropFirst(3) : its.bytes, as: UTF8.self), its.version)
    }

    /// Opens a film: out of the cloud when its computer is off or hasn't got it any more.
    func film(_ chat: String, _ path: String, _ size: Size = .small) async throws -> Film {
        try await trying(chat, path) {
            do {
                guard phone.whose(chat).live else { throw Refused(code: "away") }
                return Film(self, chat, path, size, try await open(chat, path, size))
            } catch {
                guard let copy = cloud.copy(chat, path) else { throw error }
                return Film(self, chat, path, size, copy)
            }
        }
    }

    fileprivate func openAgain(_ film: Film) async throws -> OpenedFile { try await open(film.chat, film.path, film.size) }

    // ---------- why something isn't there ----------

    /// Why a film or a text of this chat isn't there. `offline`: what is said when it is this phone that has no connection
    func whyNot(_ error: any Error, _ chat: String, offline: (String) -> String, or: String) -> String {
        let c = phone.whose(chat)
        let why = error as? Refused
        if why?.code == "damaged" { return W.copyDamaged }
        if why?.code == "busy" { return why!.words.isEmpty ? or : why!.words }
        if c.live, why?.code != "away", why?.code != "lost" { return why.flatMap { $0.words.isEmpty ? nil : $0.words } ?? or }
        return c.why == .offline ? offline(c.called) : onlyOn(chat)
    }

    /// "Only on Studio, offline since 16:02. It opens when Studio is back."
    func onlyOn(_ chat: String) -> String {
        let c = phone.whose(chat)
        return W.onlyOn(c.name, c.since.map(W.hour))
    }

    /// Why it isn't there, once it is known that its computer is off; it goes when `whenThere` comes back
    func away(_ chat: String) -> String? { phone.whose(chat).off ? onlyOn(chat) : nil }

    /// Comes back when the chat's computer is back or its copy of this file is there, or when the task is over. After a try that failed with `away` or
    /// `lost` something has to have changed since it began, or whoever asks again would ask in a circle.
    func whenThere(_ chat: String, _ path: String) async {
        let bell = phone.bell
        while !Task.isCancelled, bell.rings == tried["\(chat)|\(path)"] || !phone.whose(chat).live && cloud.copy(chat, path) == nil { await bell.next() }
    }

    /// With their computer off: what is under review in these chats, which are all on one, so that their pictures and films open from the cloud. Of a
    /// chat that is open, its topic says it.
    func about(_ chats: [String]) {
        guard let room = phone.account.room, let some = chats.first(where: { !$0.isEmpty }) else { return }
        let c = phone.whose(some)
        if c.here || !c.listed { return }
        var new: [String] = []
        for chat in chats where !chat.isEmpty && known[chat] != room.session && !new.contains(chat) { new.append(chat) }
        let ask = new.prefix(30)
        if ask.isEmpty { return }
        ask.forEach { known[$0] = room.session }
        Task {
            do {
                for (chat, files) in try await Copies.files(room, c.id, ask.map(Far.bare)) { cloud.chat(Far.far(c.id, chat), c.id, files) }
            } catch {
                ask.forEach { known[$0] = nil }
                if (error as? LinkError)?.code != "away" { faults.error("what is under review can't be read: \(error)") }
            }
        }
    }

    func forget() {
        pictures.removeAllObjects()
        coming = [:]
        known = [:]
        tried = [:]
        cloud.forget()
    }

    /// The system needs memory.
    func lighten() { pictures.removeAllObjects() }
}

/// What is long comes in pieces. While one is on its way the next is asked for too, or a line would stand still between the two for as long as it takes there and
/// back. Never more than that one: a player takes gigabytes if it is given all that there is, and whatever was asked for when somebody winds comes for nothing.
nonisolated enum Pieces {
    static let size = 256 * 1024

    /// Gives the bytes from `from` up to `to` to `take`, in their order. `read`: the bytes from the first up to the last, both included, or as many from the
    /// first as are there. Once the task is cancelled nothing more is asked for.
    static func each(_ from: Int, _ to: Int, _ read: @escaping @Sendable (_ from: Int, _ to: Int) async throws -> Data, _ take: (Data) -> Void) async throws {
        nonisolated func ask(_ at: Int) -> Task<Data, any Error>? {
            at < to ? Task { try await read(at, min(to, (at / size + 1) * size) - 1) } : nil
        }
        var at = from
        var next = ask(at)
        while let now = next {
            let after = (at / size + 1) * size
            let ahead = ask(after)
            let part = try await withTaskCancellationHandler { try await now.value } onCancel: {
                now.cancel()
                ahead?.cancel()
            }
            try Task.checkCancellation()
            guard !part.isEmpty else { throw Refused(code: "failed") }
            take(part)
            at += part.count
            next = at == after ? ahead : ask(at)
        }
    }
}

/// A film that is open, readable from any place without loading it whole. A break is waited out; or it goes on out of the cloud, when the same content
/// is there.
@Observable
final class Film {
    private static let keep = 128 // pieces of a film that stay in memory: 32 MB

    let chat, path: String
    let size: Files.Size
    /// `video/mp4`
    let kind: String
    /// Its SHA-256
    let version: String?
    /// How many bytes it has
    let length: Int
    let seconds: Double?
    let width, height: Double?
    /// It comes out of the cloud.
    private(set) var isCopy = false
    /// It is the version before the newest, which isn't all there yet.
    private(set) var isOlder = false
    /// Of what the player asks for and isn't there yet, or of the newer version: how much is up, of a hundred. Nothing when all is well
    private(set) var share: Int?
    /// It can't go on.
    private(set) var failed: Refused?

    @ObservationIgnored private let files: Files
    @ObservationIgnored private var f: OpenedFile?
    @ObservationIgnored private var copy: Copy?
    @ObservationIgnored private var had: [Int: Task<Data?, any Error>] = [:]
    @ObservationIgnored private var order: [Int] = []

    fileprivate init(_ files: Files, _ chat: String, _ path: String, _ size: Files.Size, _ f: OpenedFile) {
        (self.files, self.chat, self.path, self.size, self.f, version) = (files, chat, path, size, f, Far.bare(f.file))
        (kind, length, seconds, width, height) = (f.kind, f.bytes, f.seconds, f.width, f.height)
    }

    fileprivate init(_ files: Files, _ chat: String, _ path: String, _ size: Files.Size, _ copy: Copy) {
        (self.files, self.chat, self.path, self.size) = (files, chat, path, size)
        let told = copy.told
        (kind, version, length, seconds, width, height) = (told.kind, Step.some(told.sha256), told.lies.bytes, told.seconds, told.width, told.height)
        goOn(copy)
    }

    /// The film goes on out of the cloud.
    private func goOn(_ copy: Copy) {
        self.copy = copy
        copy.tell = { [weak self] in self?.look() }
        look()
    }

    private func look() {
        if !isCopy { isCopy = true }
        if isOlder != (copy?.newer != nil) { isOlder = copy?.newer != nil }
        if share != copy?.share { share = copy?.share }
    }

    /// The bytes from `from` on, up to and with `to`. What comes back may end earlier, at the end of a piece: then ask again from there.
    func bytes(from: Int, to: Int) async throws -> Data {
        guard from >= 0, from < length, to >= from else { throw Refused(code: "gone") }
        try Task.checkCancellation() // the player is at another place already
        let count = to - from + 1
        do {
            if copy == nil {
                let n = from / Pieces.size
                if let part = try await piece(n) { return part.dropFirst(from - n * Pieces.size).prefix(count) }
            }
            return try await copy!.from(from).prefix(count)
        } catch {
            if copy != nil, !Task.isCancelled, let why = error as? Refused { failed = why }
            throw error
        }
    }

    // Pieces stay in memory while the film is open, so going back and forth asks for nothing twice.
    private func piece(_ n: Int) async throws -> Data? {
        let p = had[n] ?? Task { try await read(n) }
        had[n] = p
        order.removeAll { $0 == n }
        order.append(n)
        if order.count > Self.keep { had[order.removeFirst()] = nil }
        do { return try await p.value } catch {
            if had[n] == p { had[n] = nil }
            throw error
        }
    }

    // Nothing when the film went on out of the cloud meanwhile
    private func read(_ n: Int) async throws -> Data? {
        let phone = files.phone!
        let from = n * Pieces.size
        while true {
            do { return try await phone.whose(chat).read(f!.file, from, min(length, from + Pieces.size) - 1) } catch let e as Refused {
                guard e.code == "lost" || e.code == "away" else { throw e } // the film itself has changed: the player says so
                while !phone.whose(chat).live {
                    if Task.isCancelled { throw e }
                    if let copy = copy ?? files.cloud.copy(chat, path), copy.told.sha256 == Far.bare(f!.file) {
                        goOn(copy)
                        return nil
                    }
                    await phone.bell.next()
                }
                let again = try await files.openAgain(self)
                guard again.file == f!.file else { throw Refused(code: "gone") } // another content under the player's hands
                f = again
            }
        }
    }

    func close() {
        copy?.end()
        had.values.forEach { $0.cancel() }
        had = [:]
        order = []
    }
}
