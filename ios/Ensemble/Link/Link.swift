import CryptoKit
import Foundation
import Network

nonisolated struct Device: Codable, Hashable, Identifiable {
    let id: String
    var name: String
}

/// A workspace this phone has joined, as the list had it last. `again`: it has to join once more.
nonisolated struct Joined {
    let id: String
    var used: Date
    var rights: String?
    var computers: [Device]
    var again: Bool
}

/// A computer of the person's: whether it is connected, and when it was last.
nonisolated struct Present: Identifiable {
    let id: String
    var name: String
    var here: Bool
    var since: Date?
}

nonisolated enum Frame: Sendable {
    case text(String), bytes(Data)
}

nonisolated enum LinkState {
    case connecting, connected, away, over
}

/// A sealed copy as the workspace keeps it (cloud/src/copies.ts). `at`: when it was written, in milliseconds by the workspace's clock; `bytes` is
/// empty for one that is gone.
nonisolated struct Row: Sendable {
    let id: String
    let writer: String
    let epoch: Int
    let n: Int
    let at: Double
    let bytes: Data
}

/// The workspace while it can be reached. `ahead`: how far its clock is ahead of this one; `rights`: what this phone may do; `service`: where its
/// files are read (`v1/w/WORKSPACE/copies/FILE/N`, with `session`). A trial makes one of its own, without a link.
class Room {
    let workspace, session: String
    let service: URL
    let ahead: TimeInterval
    let rights: String?
    let computers: [Present]
    private let keys: CopiesKeys?
    private let link: Link?

    init(workspace: String, session: String, service: URL, ahead: TimeInterval, rights: String?, computers: [Present], keys: CopiesKeys? = nil, link: Link? = nil) {
        (self.workspace, self.session, self.service, self.ahead, self.rights, self.computers, self.keys, self.link) = (workspace, session, service, ahead, rights, computers, keys, link)
    }

    /// The key of the copies of one epoch. Nothing when this phone has no letter for it.
    func key(_ epoch: Int) async -> SymmetricKey? { await keys?.at(epoch) }

    /// The rows under these ids that are newer than `after`.
    func read(_ of: [String], after: Int = 0) async throws -> [Row] {
        var rows: [Row] = []
        while true {
            let some = try await question(["t": "copies", "of": .list(of.map { .string($0) }), "after": .number(Double(rows.last?.n ?? after))])
            rows += some.rows
            if some.m["more"]?.bool != true || some.rows.isEmpty { return rows }
        }
    }

    /// A command for the workspace itself.
    func ask(_ what: String, _ with: JSON? = nil) async throws -> JSON {
        try await question(["t": "do", "what": .string(what), "with": with]).m["ok"] ?? .null
    }

    private func question(_ m: JSON) async throws -> Received {
        guard let link else { throw LinkError(code: "away") }
        return try await link.question(m)
    }
}

/// `opened` comes at every new conversation with a computer, after which the app says `hello` and asks for what it watches again; `ended` when one
/// is over: what was asked in it gets no answer any more. `turned`: to `over` with `removed` or `closed`. `room` comes each time the workspace says
/// which devices there are, and with nothing when it can't be reached. `news`: what the workspace says without being asked.
protocol LinkListener: AnyObject {
    func opened(_ computer: String)
    func ended(_ computer: String)
    func came(_ frame: Frame, from computer: String)
    func turned(_ state: LinkState, _ error: LinkError?)
    func room(_ room: Room?)
    func news(_ message: JSON)
    /// Whether something that the app has asked a computer, or sent it, has no answer yet
    var waits: Bool { get }
}

/// The phone's way to the person's computers through the workspace (cloud-copies.md, section 7), as phone/link/hub.js. The device holds an
/// Ed25519 key that never leaves it. It joins with a code from the computer (Join.swift), and from then on signs in by signing the workspace's challenge.
/// The code also says by which key a list of the person's devices counts: the account's, which every computer has and the workspace hasn't. The workspace
/// passes on what is sealed between the phone and each computer on the list, and keeps their copies, sealed too (Across.swift, Sealed.swift).
final class Link {
    /// A computer of the person's and the conversation with it.
    private final class Other {
        let id: String
        var name = "", seal = ""
        var there: Double? // its connection
        var since: Date?
        var talk: Talk?
        var timer: Task<Void, Never>?
        var rest = Link.shortest // how long until another conversation is tried
        init(_ id: String) { self.id = id }
    }
    private final class Talk {
        let id = Data.random(16)
        let with: Conversation
        var open = false
        init(_ with: Conversation) { self.with = with }
    }
    private static let shortest: TimeInterval = 0.5, longest: TimeInterval = 15
    /// So long nothing may come before the workspace is asked whether it is there, and so long it has to answer: a connection that has died is noticed within
    /// twice that. A line that is only slow may take longer for one `largest` message. So after each connection that was given up like this the next one has
    /// twice the patience, up to `longer` times the usual, or the same message would be begun again and again and never come. A trial has less time.
    static var patience = Duration.seconds(15)
    /// While nobody waits for anything it is asked only this often: each time costs the battery as much as a message does. A trial has less time.
    static var rest = Duration.seconds(60)
    /// Whether the networks of what it runs on count. A trial that pretends some says them by `look`, and the Mac's own changes don't come in between.
    static var hearsNetworks = true
    private static let longer = 8, largest = 256 * 1024 // what is longer comes in parts of that size

    private(set) var state = LinkState.connecting
    private let id: String
    private weak var listener: (any LinkListener)?
    private var socket: Socket?
    private var going = false, closing = false
    private var pause = Link.shortest
    private var tries = 0
    private var again: Task<Void, Never>?
    private var online: Task<Void, Never>?
    private var pulse: Task<Void, Never>?
    private var rests = false // the pulse goes by `rest`
    private var given = Link.patience // to the connection of now
    private var times = 1 // the usual patience, for the next one
    private var isInFront = true
    private var ways: [String] = [] // the phone's networks, the preferred one first
    private var way: String? // the one that the connection was opened on

    private var known: Known?
    private var me = "" // this phone's id
    private var list: Roster? // the signed list, and the keys it has for this phone
    private var keys: CopiesKeys?
    private var session = ""
    private var ahead: TimeInterval = 0
    private var all: [Other] = []
    private var counted = 0
    private var asked: [String: CheckedContinuation<Received, any Error>] = [:]

    /// Keeps a conversation with every computer on the list until `close()`.
    init(workspace: String, listener: any LinkListener) {
        (id, self.listener) = (workspace, listener)
        go()
        guard Self.hearsNetworks else { return }
        online = Task { [weak self] in
            for await path in NWPathMonitor() { self?.look(path.status == .satisfied ? path.availableInterfaces.map(\.name) : []) }
        }
    }

    /// Between two conversations nothing goes: the app asks for everything again in the next one.
    func send(_ frame: Frame, to computer: String) throws {
        guard let c = other(computer), c.talk?.open == true else { throw LinkError(code: "closed") }
        let size = switch frame {
        case .text(let words): words.utf8.count
        case .bytes(let bytes): bytes.count
        }
        if size > Conversation.largest { throw LinkError(code: "too_large") }
        says(c, frame)
        stirs()
    }

    func close() {
        if state != .over { over("closed") }
    }

    /// Behind other apps nothing is asked. In front again it is asked at once: the system may have stopped the app meanwhile.
    func inFront(_ yes: Bool) {
        if yes == isInFront { return }
        isInFront = yes
        if let socket { watch(socket, atOnce: true) }
    }

    // ---------- the connection ----------

    private func set(_ now: LinkState, _ error: LinkError? = nil) {
        if now == state || state == .over { return }
        state = now
        listener?.turned(now, error)
    }

    private func over(_ code: String) {
        for c in all where c.talk?.open == true { say(c, Packet.closed) }
        closing = true
        online?.cancel()
        again?.cancel()
        socket?.close()
        left()
        set(.over, LinkError(code: code))
    }

    private func keep() {
        if let known { Self.shelf.put(known) }
    }

    private func go() {
        if closing || socket != nil || going { return }
        going = true
        Task { await goes() }
    }

    private func goes() async {
        known = Self.shelf.get(id)
        guard let its = known, let key = try? its.signs else { return over("removed") }
        me = idOf(key.publicKey.rawRepresentation)
        takes(its.list)
        let on = ways.first
        let s: Socket
        do {
            s = try await Self.open(its.service, id, key, ["t": "sign_in"])
        } catch {
            going = false
            tries += 1
            if tries >= 2 { set(.away) }
            return goAgain()
        }
        going = false
        if closing { return s.close() }
        (socket, way, given) = (s, on ?? ways.first, Self.patience * times)
        watch(s)
        // What is long comes in parts (the workspace's `sendParts`), and is one message put together
        var parts: [String: String] = [:]
        // One after the other, also what has to be worked out
        while socket === s, let text = try? await s.next() {
            // The next connection begins at the usual again. This one keeps what it has, since the other parts take as long
            if text.utf8.count >= Self.largest { times = 1 }
            guard var heard = await Received.read(text) else { continue }
            if heard.t == "part" {
                let part = heard.m["id"]?.string ?? ""
                parts[part, default: ""] += heard.m["text"]?.string ?? ""
                guard heard.m["last"]?.bool == true, let whole = parts.removeValue(forKey: part), let its = await Received.read(whole) else { continue }
                heard = its
            }
            if socket === s { hear(heard) }
        }
        guard socket === s else { return }
        left()
        if closing { return }
        if s.code == 4003 { return removed() }
        set(s.code == 4002 ? .connecting : .away)
        goAgain(s.code == 4002 ? 0 : nil)
    }

    private func removed() {
        Self.shelf.remove(id)
        over("removed")
    }

    /// The workspace can't be reached any more.
    private func left() {
        socket = nil
        pulse?.cancel()
        for c in all {
            c.there = nil
            hangUp(c)
        }
        let waited = asked.values
        asked = [:]
        waited.forEach { $0.resume(throwing: LinkError(code: "away")) }
        listener?.room(nil)
    }

    private func goAgain(_ after: TimeInterval? = nil) {
        if closing { return }
        let wait = after ?? pause
        pause = min(pause * 2, Self.longest)
        again?.cancel()
        again = later(wait) { $0.go() }
    }

    /// The phone's networks have changed: it can use these now, the preferred one first, or none.
    func look(_ now: [String]) {
        if now != ways { (times, given) = (1, Self.patience) }
        ways = now
        if closing { return }
        guard let socket else {
            if now.isEmpty { return }
            pause = Self.shortest
            return go()
        }
        guard isInFront else { return }
        // A connection has ended when the phone is on other networks than the one it goes over, whether anybody says so or not. Any other change it may
        // outlive, also a moment without any
        if let way, !now.isEmpty, !now.contains(way) { lost(socket, again: 0) } else { watch(socket, atOnce: true) }
    }

    // Whether the other end is still there: one that has gone says nothing, and neither does one with nothing to say. `atOnce`: something has happened that
    // many connections don't outlive, so it is asked now, and has less time to answer
    private func watch(_ s: Socket, atOnce: Bool = false) {
        pulse?.cancel()
        rests = false
        guard isInFront else { return }
        pulse = Task { [weak self, given] in
            do {
                var there = true
                if atOnce { there = try await s.answers(within: given / 3) }
                while there {
                    try await s.quiet { self?.quiet(s) ?? given }
                    there = try await s.answers(within: given)
                }
            } catch { return } // nobody wants to know any more
            guard let self else { return }
            times = min(times * 2, Self.longer)
            lost(s)
        }
    }

    /// How long nothing may come as it is now
    private func quiet(_ s: Socket) -> Duration {
        rests = !s.isOwed && asked.isEmpty && listener?.waits != true
        return rests ? max(Self.rest, given) : given
    }

    /// Something goes out: whoever waits for its answer isn't to wait for the end of a long rest first.
    private func stirs() { if rests, let socket { watch(socket) } }

    /// Nothing comes over this connection any more, though nobody has ended it.
    private func lost(_ s: Socket, again: TimeInterval? = nil) {
        guard socket === s else { return }
        s.cut()
        left()
        set(.away)
        goAgain(again)
    }

    /// `act` after so many seconds and a little more, so that not all come at once.
    private func later(_ seconds: TimeInterval, _ act: @escaping (Link) -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(seconds + .random(in: 0..<0.3)))) != nil, let self else { return }
            act(self)
        }
    }

    private func hear(_ heard: Received) {
        let m = heard.m
        switch heard.t {
        case "signed_in":
            tries = 0
            pause = Self.shortest
            session = m["session"]?.string ?? ""
            ahead = (m["now"]?.number ?? 0) / 1000 - Date.now.timeIntervalSince1970
            known?.used = .now
            return keep()
        case "computers": return devices(m)
        case "pass":
            if let c = other(m["from"]?.string), let packet = heard.packet { sealed(c, packet) }
            return
        case "away":
            if let c = other(m["to"]?.string), c.there != nil { absent(c) }
            return
        default: break
        }
        let error = m["error"].map { LinkError(code: $0["code"]?.string ?? "failed", words: $0["words"]?.string ?? "") }
        if let id = m["id"]?.string, let waits = asked.removeValue(forKey: id) {
            if let error { waits.resume(throwing: error) } else { waits.resume(returning: heard) }
        } else if heard.t == "error" {
            if error?.code == "removed" { removed() }
        } else {
            listener?.news(m)
        }
    }

    fileprivate func question(_ m: JSON) async throws -> Received {
        guard let socket else { throw LinkError(code: "away") }
        counted += 1
        let it = "q\(counted)"
        var m = m
        m["id"] = .string(it)
        stirs()
        return try await withCheckedThrowingContinuation {
            asked[it] = $0
            socket.send(m.text)
        }
    }

    // ---------- who is there ----------

    private func other(_ id: String?) -> Other? { all.first { $0.id == id } }

    /// Of the lists that the account's key signed the newest one counts, whatever the workspace says.
    private func takes(_ signed: String?) {
        guard let its = known, let other = Roster(signed, workspace: id, account: its.account), let signed, other.number > list?.number ?? -1 else { return }
        list = other
        keys = CopiesKeys(other, id: me, own: its.sealing, account: its.account)
        known?.list = signed
        keep()
    }

    /// All devices as the workspace has them, and the signed list.
    private func devices(_ m: JSON) {
        takes(m["roster"]?.string)
        guard let list else { return }
        all.removeAll { c in
            if list.others.contains(where: { $0.id == c.id }) { return false }
            hangUp(c)
            return true
        }
        let had = all
        all = list.others.map { x in
            let c = had.first { $0.id == x.id } ?? Other(x.id)
            (c.name, c.seal) = (x.name, x.seal)
            let at = m["computers"]?.list?.first { $0["id"]?.string == x.id }
            let here = at?["connected"]?.bool == true ? at?["here"]?.number : nil
            if here != c.there {
                c.there = here
                hangUp(c)
            }
            c.since = date(at?["used"]?.string)?.addingTimeInterval(-ahead)
            return c
        }
        set(.connected)
        room()
        all.forEach(dial)
    }

    private func room() {
        guard let known else { return }
        listener?.room(Room(workspace: id, session: session, service: known.service, ahead: ahead, rights: list?.computers.first { $0.id == me }?.rights,
                            computers: all.map { Present(id: $0.id, name: $0.name, here: $0.there != nil, since: $0.since) }, keys: keys, link: self))
    }

    /// A computer has gone, or sleeps: the workspace found out when this phone had something for it.
    private func absent(_ c: Other) {
        c.there = nil
        c.since = .now
        hangUp(c)
        room()
    }

    // ---------- the conversation with each computer ----------

    private func say(_ c: Other, _ kind: UInt8, _ bytes: Data = Data()) {
        guard let talk = c.talk else { return }
        // Written by hand, since this is what is long; an id and base64url need nothing around them
        socket?.send(#"{"t":"pass","to":"\#(c.id)","sealed":"\#(Packet(kind, talk.id, bytes).bytes.b64)"}"#)
    }

    private func says(_ c: Other, _ frame: Frame) {
        c.talk?.with.seal(frame).forEach { say(c, Packet.piece, $0) }
    }

    private func dial(_ c: Other) {
        guard c.talk == nil, c.there != nil, let seal = Data(b64: c.seal), let with = Conversation(seal) else { return }
        c.timer?.cancel()
        c.talk = Talk(with)
        say(c, Packet.open, with.first)
        c.timer = Task { [weak self] in
            if (try? await Task.sleep(for: Self.answersIn)) != nil { self?.redial(c) }
        }
    }

    private func hangUp(_ c: Other) {
        c.timer?.cancel()
        let was = c.talk
        c.talk = nil
        if was?.open == true { listener?.ended(c.id) }
    }

    private func redial(_ c: Other) {
        hangUp(c)
        c.timer = later(c.rest) { $0.dial(c) }
        c.rest = min(c.rest * 2, Self.longest)
    }

    private func sealed(_ c: Other, _ p: Packet) {
        // This phone may be connected twice for a moment: each connection knows its own
        guard let talk = c.talk, p.id == talk.id else { return }
        if p.kind == Packet.closed { return redial(c) }
        if p.kind == Packet.answer, !talk.open {
            guard let key = try? known?.signs, let greeting = try? talk.with.answered(p.rest, id: me, sign: key.signature(for:)) else { return redial(c) }
            c.timer?.cancel()
            talk.open = true
            says(c, .text(greeting))
            listener?.opened(c.id)
            return
        }
        guard p.kind == Packet.piece, talk.open else { return }
        guard let got = talk.with.open(p.rest) else {
            say(c, Packet.closed)
            return redial(c)
        }
        c.rest = Self.shortest
        if case .whole(let frame) = got { listener?.came(frame, from: c.id) }
    }
}

/// A message of the workspace's, with what is long in it already read.
private nonisolated struct Received: Sendable {
    let t: String
    let m: JSON
    var packet: Packet?
    var rows: [Row] = []

    /// Nothing for what is no message.
    @concurrent static func read(_ text: String) async -> Received? {
        guard let m = JSON(text), let t = m["t"]?.string else { return nil }
        var its = Received(t: t, m: m)
        if t == "pass" { its.packet = Packet(Data(b64: m["sealed"]?.string)) }
        if t == "copies" {
            its.rows = (m["rows"]?.list ?? []).compactMap { r in
                guard let id = r["id"]?.string, let writer = r["writer"]?.string, let epoch = r["epoch"]?.int, let n = r["n"]?.int else { return nil }
                return Row(id: id, writer: writer, epoch: epoch, n: n, at: r["at"]?.number ?? 0, bytes: Data(b64: r["bytes"]?.string) ?? Data())
            }
        }
        return its
    }
}
