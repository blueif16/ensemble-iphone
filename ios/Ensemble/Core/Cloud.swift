import CryptoKit
import Foundation

/// What is up for review or kept by the person, out of the cloud: also while its computer is off (cloud-copies.md, sections 6 and 14). It lies
/// there in sealed pieces of 1 MiB, each opened here alone, so a film plays before all of it is up, and waits where it isn't yet. Phone and Topic say what
/// there is (`enter`, `chat`, `up`); Files asks for it. As phone/pieces.js.
final class Cloud {
    private(set) var room: Room?
    private let bell: Bell
    /// Rises with everything that is new, so that nobody who waits misses it
    private(set) var turn = 0
    /// Chat -> its files there, and the computer that sealed them
    private var chats: [String: (writer: String, files: [ShownFile])] = [:]
    /// File -> how many of its pieces are there
    private var ups: [String: (up: Int, pieces: Int)] = [:]
    /// Files whose pieces the workspace doesn't keep any more
    private var gone: Set<String> = []

    init(_ bell: Bell) { self.bell = bell }

    private func news() {
        turn += 1
        bell.ring()
    }

    /// This phone is signed in: the pieces can be got.
    func enter(_ room: Room?, anew: Bool) {
        self.room = room
        if anew { news() }
    }

    /// What of this chat is there now, as its copy names it. `writer`: the computer that sealed it
    func chat(_ chat: String, _ writer: String, _ files: [ShownFile]) {
        chats[chat] = (writer, files)
        news()
    }

    /// So many pieces of this file are there, says the workspace. None of none: it doesn't keep the file any more.
    func up(_ file: String, _ up: Int, _ pieces: Int) {
        if pieces > 0 { ups[file] = (up, pieces) } else { gone.insert(file) }
        news()
    }

    /// How far it is, said beside a piece that isn't there yet
    fileprivate func heard(_ file: String, _ up: Int, _ of: Int) { if up > ups[file]?.up ?? -1 { ups[file] = (up, of) } }

    func isGone(_ file: String) -> Bool { gone.contains(file) }

    /// How much of a file is there, of a hundred
    func share(_ file: String) -> Int { ups[file].map { $0.up * 100 / $0.pieces } ?? 0 }

    /// A chat's file of this name; nothing when it isn't there. While a new version goes up, the one before it, which is all there.
    func copy(_ chat: String, _ path: String) -> Copy? {
        let name = Self.slashes(Self.file(path))
        guard let (writer, files) = chats[chat], room != nil else { return nil }
        let mine = files.filter { Self.slashes($0.path) == name || $0.named.contains(name) }
        guard let f = mine.min(by: { $0.named.firstIndex(of: name) ?? -1 < $1.named.firstIndex(of: name) ?? -1 }) else { return nil }
        let before = f.before.first.flatMap { !gone.contains($0.lies.file) && share(f.lies.file) < 100 ? $0 : nil }
        let use = before ?? f
        return gone.contains(use.lies.file) ? nil : Copy(self, use, writer, newer: before == nil ? nil : f.lies.file)
    }

    /// The same as a picture for a phone: the file's smaller one, a film's first frame, or a picture that is small enough itself
    func small(_ chat: String, _ path: String) -> Copy? {
        guard let copy = copy(chat, path) else { return nil }
        var f = copy.told
        if let small = f.small { (f.lies, f.kind) = (small, "image/jpeg") } else if !f.kind.hasPrefix("image/") { return nil }
        return gone.contains(f.lies.file) ? nil : Copy(self, f, copy.writer, newer: nil)
    }

    /// The files that the person keeps there of this chat and that nothing in it shows, as things an agent shows; all that are there, when nothing else of
    /// the chat is.
    func beside(id: String, _ items: [Item], _ workflow: Flow?) -> [Shown] {
        let mine = (chats[id]?.files ?? []).filter { ($0.kept || items.isEmpty) && !gone.contains($0.lies.file) }
        if mine.isEmpty { return [] }
        var named: Set<String> = []
        func look(_ x: JSON) {
            switch x {
            case .string(let s): named.insert(Self.slashes(Self.file(s)))
            case .list(let l): l.forEach(look)
            case .object(let o): o.values.forEach(look)
            default: break
            }
        }
        items.forEach { look(JSON(encoding: $0)) }
        if let workflow { look(JSON(encoding: workflow)) }
        return mine.filter { f in !([f.path] + f.named).contains { named.contains(Self.slashes($0)) } }
            .map { Shown(id: "file:\($0.lies.file)", show: $0.path, seconds: $0.seconds, note: Self.slashes($0.path).split(separator: "/").last.map(String.init)) }
    }

    /// There are only these computers now.
    func only(_ ids: [String]) {
        for chat in chats.keys where !ids.contains(Far.placeOf(chat)) { chats[chat] = nil }
        news()
    }

    /// None of the pieces stays on this phone, nor one that is still on its way and would be kept when it comes.
    func forget() {
        Self.session.invalidateAndCancel()
        Self.session = Self.begin()
        Self.store.removeAllCachedResponses()
    }

    /// Comes back when more is there; after a while too when nothing says that it can be reached again. `then`: the turn that is known
    fileprivate func more(than then: Int, waits: Bool) async {
        let until = ContinuousClock.now + .seconds(5)
        while turn == then, !Task.isCancelled {
            let left = until - .now
            if !waits, left <= .zero { return }
            await bell.next(within: waits ? nil : left)
        }
    }

    private static func slashes(_ path: String) -> String { path.replacing("\\", with: "/") }

    /// Without the second or the line in it: `film.mp4#t=4.5`, `text.md#L12`. A name may have a # too.
    static func file(_ path: String) -> String {
        guard let cut = path.lastIndex(of: "#") else { return path }
        let place = path[path.index(after: cut)...]
        let isLine = place.first == "L" && place.dropFirst().first.map { ("0"..."9").contains($0) } == true
        return place.contains("=") || isLine ? String(path[..<cut]) : path
    }

    // Sealed pieces never change, so they stay in the system's caches for as long as it has room.
    private static let store = URLCache(memoryCapacity: 0, diskCapacity: 256 << 20, directory: .cachesDirectory.appending(path: "pieces"))
    fileprivate private(set) static var session = begin()
    private static func begin() -> URLSession {
        let its = URLSessionConfiguration.default
        its.urlCache = store
        return URLSession(configuration: its)
    }
}

/// One file under review
final class Copy {
    private static let keep = 32 // pieces of one film that stay in memory

    let told: ShownFile
    let writer: String
    /// The version after this one, which isn't all there
    let newer: String?
    private let cloud: Cloud
    private let count: Int
    private var waits = 0
    private var over = false
    private var had: [Int: Task<Data, any Error>] = [:]
    /// The last one used is the last to go
    private var order: [Int] = []
    /// How much is there has changed.
    var tell: () -> Void = {}

    fileprivate init(_ cloud: Cloud, _ told: ShownFile, _ writer: String, newer: String?) {
        (self.cloud, self.told, self.writer, self.newer) = (cloud, told, writer, newer)
        count = Sealed.pieces(told.lies.bytes)
    }

    /// Of what is asked for and isn't there yet, or of the newer version: how much is up. Nothing when all is well
    var share: Int? { newer.map(cloud.share) ?? (waits > 0 ? cloud.share(told.lies.file) : nil) }

    /// What stands from byte `at` on, to the end of its piece. A piece that isn't there yet is waited for.
    func from(_ at: Int) async throws -> Data {
        let n = at < Sealed.first ? 0 : 1 + (at - Sealed.first) / Sealed.next
        return try await piece(n).dropFirst(at - Sealed.place(n))
    }

    func whole() async throws -> Data {
        var all = Data(capacity: told.lies.bytes)
        for n in 0..<count { all += try await piece(n) }
        return all
    }

    private func piece(_ n: Int) async throws -> Data {
        let p = had[n] ?? Task { try await read(n) }
        had[n] = p
        order.removeAll { $0 == n }
        order.append(n)
        if order.count > Self.keep { had[order.removeFirst()] = nil }
        do { return try await p.value } catch {
            if had[n] == p {
                had[n] = nil
                order.removeAll { $0 == n }
            }
            throw error
        }
    }

    private func read(_ n: Int) async throws -> Data {
        let lies = told.lies
        var tries = 0
        while true {
            let sealed = try await get(n, anew: tries > 0)
            guard let room = cloud.room, let key = await room.key(lies.epoch) else { throw Refused(code: "no_key") }
            let what = Sealed.what(room.workspace, lies.epoch, "file", writer, lies.file)
            if let its = await Self.open(key, what, lies.head, n, last: n + 1 == count, sealed) { return its }
            // Once more, and not out of the phone's own store
            if tries > 0 {
                faults.error("piece \(n) of \(lies.file) doesn't open")
                throw Refused(code: "damaged")
            }
            tries += 1
        }
    }

    @concurrent private nonisolated static func open(_ key: SymmetricKey, _ what: String, _ head: String, _ n: Int, last: Bool, _ sealed: Data) async -> Data? {
        let text = head.replacing("-", with: "+").replacing("_", with: "/")
        guard let at = Data(base64Encoded: text + String(repeating: "=", count: (4 - text.count % 4) % 4)), at.count == Sealed.head else { return nil }
        // The header stands before the first piece too, where only the chat's word for it counts
        if n == 0, sealed.prefix(Sealed.head) != at { return nil }
        return try? Sealed.open(Sealed.key(key, at, what), at, n, last: last, sealed)
    }

    /// Piece `n` as it lies there, once it does
    private func get(_ n: Int, anew: Bool) async throws -> Data {
        let file = told.lies.file
        var missing = false
        func turn(_ now: Bool) {
            if now != missing { waits += now ? 1 : -1 }
            missing = now
        }
        while true {
            if over || Task.isCancelled {
                turn(false)
                throw Refused(code: "gone")
            }
            let then = cloud.turn
            guard let room = cloud.room else { throw Refused(code: "away") }
            var ask = URLRequest(url: room.service.appending(path: "v1/w/\(room.workspace)/copies/\(file)/\(n)"), cachePolicy: anew ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy)
            ask.setValue("Bearer \(room.session)", forHTTPHeaderField: "Authorization")
            let got = try? await Cloud.session.data(for: ask)
            let answer = got?.1 as? HTTPURLResponse
            turn(answer?.statusCode == 404)
            if let sealed = got?.0, answer.map({ (200..<300).contains($0.statusCode) }) == true {
                tell()
                return sealed
            }
            if answer?.statusCode == 410 {
                cloud.up(file, 0, 0)
                throw Refused(code: "gone")
            }
            // What the service gives in a day is used up: no other try helps before tomorrow
            if answer?.statusCode == 429 { throw Refused(code: "busy", words: got.flatMap { JSON(data: $0.0) }?["error"]?["words"]?.string ?? "") }
            let up = (answer?.value(forHTTPHeaderField: "x-up") ?? "").split(separator: "/").compactMap { Int($0) }
            if up.count == 2, up[1] > 0 { cloud.heard(file, up[0], up[1]) }
            tell()
            // What isn't up yet is asked for when more is; else the workspace can't be reached, or has to be signed in to again
            await cloud.more(than: then, waits: missing)
        }
    }

    func end() {
        over = true
        had.values.forEach { $0.cancel() }
    }
}
