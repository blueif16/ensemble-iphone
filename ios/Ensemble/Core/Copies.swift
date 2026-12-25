import CryptoKit
import Foundation

/// What a computer wrote into the cloud for this phone, read while it is off (cloud-copies.md, sections 5, 7 and 14): its lists, and each chat
/// as its head and its turns. All of it is sealed; the link hands over the rows and the keys. `writer`: that computer. Only what it wrote counts, whatever
/// else lies under the same names. As phone/copies.js.
enum Copies {
    private static let last = 200 // of a chat's messages, as many as the computer shows
    private static let first = 10 // turns that are asked for at first; most chats have their last messages in them
    private static let atOnce = 30 // things that one question may be about

    /// `state`: nothing when there is nothing new. `at`: when it was written, by this phone's clock, and `v` by the computer's; `n`: where it stands in
    /// the cloud. `files`: what of a chat is there beside what was said
    struct Copied {
        var state: Things?
        var v = 0.0
        var at = 0.0
        var n = 0
        var note: ChatTopic.Note?
        var files: [ShownFile]?
    }

    /// Where a computer says what the person keeps in the cloud of it, and which chats have a file there: also while its chats don't go up
    private static func keptOf(_ writer: String) -> String { "lists/\(writer)/cloud" }
    private nonisolated enum Written: Sendable {
        case told(Told), head(Head), listed(KeptChats)
        var told: Told? { if case .told(let x) = self { x } else { nil } }
        var head: Head? { if case .head(let x) = self { x } else { nil } }
        var listed: KeptChats? { if case .listed(let x) = self { x } else { nil } }
    }

    /// One of the things that a phone watches, as the computer wrote it last. `at`, `n` and `note`: what this phone has of it, and whether it has `seen`
    /// what was said in the chat. `note` of what comes: `damaged`, `coming` when some of a chat's turns aren't there yet, or `absent` when none of what was
    /// said in it is
    static func of(_ room: Room, _ writer: String, _ what: String, _ id: String?, at: Double, n: Int, note: Bool, seen: Bool = false) async throws -> Copied {
        if what == "chat", let id { return try await chat(room, writer, id, at: at, n: note ? 0 : n, seen: seen) }
        if what == "chats" { return try await chats(room, writer, n: n) }
        guard ["inbox", "machine"].contains(what), let list = try await contents(room, writer, ["lists/\(writer)/\(what)"], { its, _ in Told(its) }, after: n).values.first else { return Copied() }
        guard let its = list.its else { return Copied(note: .damaged) }
        return Copied(state: Things(items: its.items), v: its.v, at: list.at, n: list.n)
    }

    private static func chats(_ room: Room, _ writer: String, n: Int) async throws -> Copied {
        let list = "lists/\(writer)/chats", kept = keptOf(writer)
        let read: @Sendable (JSON?, String) -> Written? = { its, id in id == kept ? KeptChats(its).map(Written.listed) : Told(its).map(Written.told) }
        var got = try await contents(room, writer, [list, kept], read, after: n)
        if got.isEmpty { return Copied() }
        // Only one of the two is new: the other one belongs to it all the same
        let other = [list, kept].filter { n > 0 && got[$0] == nil }
        if !other.isEmpty { got.merge(try await contents(room, writer, other, read)) { $1 } }
        let (all, some) = (got[list], got[kept])
        if (all ?? some)?.its == nil { return Copied(note: .damaged) }
        let told = all?.its?.told, listed = some?.its?.listed
        let cards = listed?.chats.map(\.card) ?? [], ids = Set(cards.map(\.id))
        // A card stands in both: the one that was written later counts
        let later = listed.map { $0.v > told?.v ?? -1 } ?? false
        func id(_ x: Item) -> String? { if case .chat(let c) = x { c.id } else { nil } }
        let mine = (told?.items ?? []).filter { !later || id($0).map(ids.contains) != true }
        let had = Set(mine.compactMap(id))
        return Copied(
            state: Things(items: mine + cards.filter { !had.contains($0.id) }.map(Item.chat)), v: max(told?.v ?? 0, listed?.v ?? 0), at: max(all?.at ?? 0, some?.at ?? 0),
            n: max(all?.n ?? 0, some?.n ?? 0))
    }

    private static func chat(_ room: Room, _ writer: String, _ id: String, at had: Double, n: Int, seen: Bool) async throws -> Copied {
        let name = nameOf(id), kept = keptOf(writer)
        let got = try await contents(room, writer, ["\(name)/h", kept], { its, of in of == kept ? KeptChats(its).map(Written.listed) : Head(its).map(Written.head) }, after: n)
        let first = got["\(name)/h"], some = got[kept], listed = some?.its?.listed, head = first?.its?.head
        let files = filesIn(head, listed, id), n = max(first?.n ?? 0, some?.n ?? 0)
        guard let first else {
            // What this phone has seen of the chat says more than its card
            if seen { return Copied(n: n, files: files) }
            guard let some, let listed, let card = listed.chats.first(where: { $0.card.id == id })?.card else { return Copied(note: .absent) }
            return Copied(state: Things(items: [.chat(card)]), v: listed.v, at: some.at, n: n, note: .absent, files: files)
        }
        guard let head else { return Copied(note: .damaged, files: files) }
        // What this phone saw after that was written is newer than all its turns
        guard let phone = head.phone, first.at > had else { return Copied(n: n, files: files) }
        let turns = phone.turns.keys.sorted(by: >)
        var items: [Item] = []
        var whole = true
        var (from, k) = (0, Self.first)
        while from < turns.count, items.count < last {
            let some = turns[from..<min(from + k, turns.count)]
            let got = try await contents(room, writer, some.map { "\(name)/p/\($0)" }, { its, _ in Told(its) })
            for turn in some {
                let it = got["\(name)/p/\(turn)"]?.its
                if it == nil || it!.v < phone.turns[turn]! { whole = false }
                items = (it?.items ?? []) + items
            }
            (from, k) = (from + k, atOnce)
        }
        return Copied(state: Things(items: phone.items + items.suffix(last)), v: head.v, at: first.at, n: n, note: whole ? nil : .coming, files: files)
    }

    /// What of these chats is there beside what was said: chat -> its files
    static func files(_ room: Room, _ writer: String, _ chats: [String]) async throws -> [String: [ShownFile]] {
        let kept = keptOf(writer)
        let got = try await contents(room, writer, chats.map { "\(nameOf($0))/h" } + [kept]) { its, of in of == kept ? KeptChats(its).map(Written.listed) : Head(its).map(Written.head) }
        return Dictionary(chats.compactMap { id in filesIn(got["\(nameOf(id))/h"]?.its?.head, got[kept]?.its?.listed, id).map { (id, $0) } }) { $1 }
    }

    /// The files of a chat by its head or by that list, whichever was written later; nothing when neither says any
    private static func filesIn(_ head: Head?, _ list: KeptChats?, _ chat: String) -> [ShownFile]? {
        guard let list, let beside = list.chats.first(where: { $0.card.id == chat }), !(head.map { $0.v > list.v } ?? false) else { return head?.files }
        return beside.files
    }

    static func nameOf(_ chat: String) -> String {
        SHA256.hash(data: Data("ensemble-copies/1 chat\n\(chat)".utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    private struct Content<T: Sendable> {
        /// Nothing when it doesn't open, also when it is asked for once more
        var its: T?
        var at: Double
        var n: Int
    }

    /// What lies under these ids and is newer than `after`. `read`: what is made of it, and of which id it is
    private static func contents<T: Sendable>(_ room: Room, _ writer: String, _ ids: [String], _ read: @escaping @Sendable (JSON?, String) -> T?, after: Int = 0, again: Bool = false) async throws -> [String: Content<T>] {
        var parts: [String: [Int: Row]] = [:]
        for row in try await room.read(ids, after: after) where row.writer == writer && !row.bytes.isEmpty {
            guard let cut = row.id.lastIndex(of: "/"), let n = Int(row.id[row.id.index(after: cut)...]) else { continue }
            parts[String(row.id[..<cut]), default: [:]][n] = row
        }
        var all: [String: Content<T>] = [:]
        for (id, rows) in parts {
            let there = rows.keys.sorted().map { rows[$0]! }
            // Without its key nothing of this can be read, and no other try helps
            guard let key = await room.key(there[0].epoch) else { throw LinkError(code: "no_key") }
            let whole = rows.keys.max()! + 1 == rows.count // else a piece of it is missing
            let what = Sealed.what(room.workspace, there[0].epoch, "piece", writer, id)
            let its = whole ? await open(key, what, there.map(\.bytes)) { read($0, id) } : nil
            if its == nil, again { faults.error("a copy doesn't open: \(id)") }
            all[id] = Content(its: its, at: there.map(\.at).max()! - room.ahead * 1000, n: there.map(\.n).max()!)
        }
        let bad = all.filter { $0.value.its == nil }.map(\.key)
        if !bad.isEmpty, !again { all.merge(try await contents(room, writer, bad, read, again: true)) { $1 } }
        return all
    }

    @concurrent private nonisolated static func open<T: Sendable>(_ key: SymmetricKey, _ what: String, _ pieces: [Data], _ read: @Sendable (JSON?) -> T?) async -> T? {
        guard let packed = try? await Sealed.openAll(key, what, pieces), let data = unpacked(packed) else { return nil }
        return read(JSON(data: data))
    }

    /// What lies in a gzip file: its head, raw deflate, 8 bytes of sums
    nonisolated static func unpacked(_ gzip: Data) -> Data? {
        let b = [UInt8](gzip)
        guard b.count > 18, b[0] == 0x1f, b[1] == 0x8b, b[2] == 8 else { return nil }
        var i = 10
        if b[3] & 4 != 0 { i += 2 + Int(b[10]) + Int(b[11]) << 8 }
        for flag: UInt8 in [8, 16] where b[3] & flag != 0 { // a name, a comment: up to a zero
            guard i < b.count, let end = b[i...].firstIndex(of: 0) else { return nil }
            i = end + 1
        }
        if b[3] & 2 != 0 { i += 2 }
        guard i < b.count - 8 else { return nil }
        return try? (Data(b[i..<b.count - 8]) as NSData).decompressed(using: .zlib) as Data
    }
}
