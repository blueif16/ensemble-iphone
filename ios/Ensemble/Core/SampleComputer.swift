#if DEBUG
import CryptoKit
import Foundation

// The sample's computers (Sample.swift) as they answer once the app is connected to them. All that is pressed goes the way that it goes to a real one, is
// answered as by one, and something comes of it, so a program can use the app as a person does (ios/Walk/). What they were asked they say to whoever wants to
// look (`heard`). No service is behind it: they live in the app, and the workspace between them says yes to everything.

/// What the sample's computers have
final class SampleHome {
    let places: [SamplePlace]
    let scene: Set<String>
    /// Nothing before this phone is connected, and once it was disconnected
    var joined: Joined?
    /// Each command as it arrives, with the computer's name
    var heard: (JSON) -> Void = { _ in }
    /// How a computer seals notifications for this phone; and that it shows on the lock screen what agents do
    var rings: (RingKeys.Theirs) -> Void = { _ in }
    var tells: () -> Void = {}
    fileprivate(set) weak var wire: SampleWire?

    init(_ places: [SamplePlace], _ scene: Set<String>) {
        (self.places, self.scene) = (places, scene)
        let rights = scene.contains("look") ? "look" : scene.contains("everything") ? "everything" : "take_part"
        if !scene.contains("start") { joined = Joined(id: String(repeating: "0", count: 32), used: .now, rights: rights, computers: places.map { Device(id: $0.id, name: $0.name) }, again: false) }
    }

    /// The agent that is at work on the second film has it ready
    func finishes() {
        places[0].change("tram") {
            ($0.chat.workflow, $0.waits, $0.chat.last) = (Sample.tramFlow(waits: true), Sample.tramWaits(), Sample.ago(0))
            $0.says("Draft 2 is ready, with half of the rain.")
        }
        wire?.changed()
    }
}

/// One of them
final class SamplePlace {
    let id, name: String
    fileprivate(set) var talks: [Sample.Talk]
    /// What waits and is in no chat of these
    private var more: [Item]
    private let machine: Item, files: [Item]
    private var asks: [Item]
    let projects: [Project], workflows: [Workflow]
    let isOn: Bool
    let since = Date.now - 47 * 60

    init(_ id: String, _ name: String, _ talks: [Sample.Talk] = [], more: [Item] = [], machine: Item, files: [Item] = [], asks: [Item] = [], projects: [Project] = [], workflows: [Workflow] = [], isOn: Bool = true) {
        (self.id, self.name, self.talks, self.more, self.machine, self.files, self.asks, self.projects, self.workflows, self.isOn) = (id, name, talks, more, machine, files, asks, projects, workflows, isOn)
    }

    /// The things of a list, or of a chat by its id. Nothing where there is none
    func shown(_ what: String, _ chat: String) -> [Item]? {
        switch what {
        case "inbox": talks.compactMap(\.waits) + more
        case "chats": projects.map { .project(Project(id: $0.id, title: $0.title, last: $0.last)) } + talks.map { .chat($0.chat) }
        case "chat": talks.first { $0.chat.id == chat }.map { [.chat($0.chat)] + ($0.chat.workflow.map { [.workflow($0)] } ?? []) + $0.items }
        case "machine": [machine]
        case "files": files
        case "asks": asks
        default: []
        }
    }

    func has(_ chat: String) -> Bool { talks.contains { $0.chat.id == chat } }
    fileprivate func change(_ chat: String, _ how: (inout Sample.Talk) -> Void) { if let i = talks.firstIndex(where: { $0.chat.id == chat }) { how(&talks[i]) } }

    // ---------- what they are asked ----------

    /// What comes of it. `after`: what the agent of that chat does then
    fileprivate func does(_ what: String, _ with: JSON, after: (_ chat: String, _ doing: String, _ then: @escaping (inout Sample.Talk) -> Void) -> Void) throws -> JSON {
        func words(_ k: String) -> String { with[k]?.string ?? "" }
        let chat = words("chat")
        switch what {
        case "project.list": return ["projects": JSON(encoding: projects)]
        case "workflow.list": return ["workflows": JSON(encoding: workflows)]
        case "chat.new", "workflow.run":
            let flow = workflows.first { $0.id == words("workflow") }
            let id = begins(words("words"), agent: with["agent"]?.string, project: with["project"]?.string, flow, files: Self.names(with))
            after(id, flow == nil ? "Thinking" : "Reading the workflow") { $0.says("I've begun. You hear from me when there is something to see.") }
            return ["chat": .string(id)]
        case "device.list": return ["devices": .list([["id": .string(id), "name": .string(name)], ["id": "phone", "name": "iPhone"]])]
        case "device.invite": return ["invitation": 1, "number": "428157", "link": "https://sample.invalid/#/join/428157-of-the-sample", "until": .string((Date.now + 600).ISO8601Format())]
        case "window.answer":
            asks.removeAll { $0.id == words("id") }
            return [:]
        case "publish.cancel":
            more.removeAll { if case .post(let x) = $0 { x.post == words("post") } else { false } }
            return [:]
        default: if chat.isEmpty { return [:] } // where this phone is told, and what else needs no answer
        }
        guard has(chat) else { throw Refused(code: "gone", words: W.goneChat) }
        switch what {
        case "chat.send":
            change(chat) {
                $0.hears(words("words"), files: Self.names(with))
                if case .stopped? = $0.waits { $0.waits = nil } else if case .paused? = $0.waits { $0.waits = nil }
            }
            after(chat, "Thinking") { $0.says("I've read it, and I'll do it that way.") }
        case "chat.stop": change(chat) { ($0.chat.state, $0.chat.doing, $0.chat.since) = (.paused, nil, Sample.ago(0)) }
        case "chat.answer":
            guard let its = talks.first(where: { $0.chat.id == chat })?.answer(words("request"), with) else { throw Refused(code: "gone") }
            change(chat) { ($0.waits, $0.chat.asks) = (nil, nil); $0.answers(words("request"), its) }
            after(chat, "Thinking") { $0.says("Good: \(its).") }
        case "step.approve", "step.send": return ["step": JSON(encoding: try step(chat, words("step"), with, approves: what == "step.approve", after))]
        case "chat.rename": change(chat) { $0.chat.title = words("title") }
        case "chat.pin": change(chat) { $0.chat.pinned = with["pinned"]?.bool ?? false }
        case "chat.archive": talks.removeAll { $0.chat.id == chat }
        default: break
        }
        return [:]
    }

    /// Of photos and files that came with a message, what they are called
    private static func names(_ with: JSON) -> [String] { (with["sent"]?.list ?? []).compactMap { $0["name"]?.string } }

    private func begins(_ words: String, agent: String?, project: String?, _ workflow: Workflow?, files: [String]) -> String {
        let id = "new-\(talks.count)", title = String((words.split(whereSeparator: ".\n?!".contains).first ?? "New").prefix(48))
        var chat = Chat(id: id, title: title, agent: agent?.contains("codex") == true ? "Codex" : "Claude", state: .working, since: Sample.ago(0), last: Sample.ago(0), project: project)
        chat.workflow = workflow.map { Flow(id: "workflow", project: title, from: $0.id.split(separator: ":").last.map(String.init), steps: $0.steps, tone: .agent, word: "Working") }
        talks.append(Sample.Talk(chat: chat, items: []))
        change(id) { $0.hears(words, files: files) }
        return id
    }

    /// An approval, one of several, or notes, after which there is another draft
    private func step(_ chat: String, _ id: String, _ with: JSON, approves: Bool, _ after: (String, String, @escaping (inout Sample.Talk) -> Void) -> Void) throws -> Step {
        guard let k = talks.first(where: { $0.chat.id == chat })?.chat.workflow?.steps.firstIndex(where: { $0.id == id }), var step = talks.first(where: { $0.chat.id == chat })?.chat.workflow?.steps[k],
              step.status == .waiting, let last = step.rounds.last else { throw Refused(code: "gone") }
        guard last.version == with["version"]?.string else { throw Refused(code: "stale") }
        let notes = with["notes"]?.list ?? [], chose = !approves && notes.count == 1 && notes[0]["words"]?.string == W.thisOne, ends = approves || chose
        step.rounds[step.rounds.count - 1].you = You(did: approves ? "approved" : chose ? "chose" : "notes", notes: ends ? nil : notes.count, first: approves ? nil : notes.first?["words"]?.string, at: Sample.ago(0))
        if ends { step.status = .done }
        change(chat) {
            ($0.chat.workflow!.steps[k], $0.waits) = (step, nil)
            $0.hears(approves ? "\(W.approve): \(step.label)" : notes.compactMap { $0["words"]?.string }.joined(separator: "\n"))
        }
        after(chat, ends ? "Writing it down" : "Reading your notes") {
            if ends { return $0.says("It is in the project's folder.") }
            // The file of the next draft has the next number in its name, where names have one
            let show = last.show.map { had in Kinds.draft(had).map { had.replacing("-v00\($0).", with: "-v00\($0 + 1).") } ?? had }
            let next = Round(version: "\(show ?? id)@\(step.rounds.count + 1)", show: show, look: "Is it what you meant?", picture: last.picture, seconds: last.seconds, at: Sample.ago(0), worked: 200)
            $0.chat.workflow!.steps[k].rounds.append(next)
            $0.waits = .step(StepWaits(id: "\(chat)/\(id)", chat: chat, title: $0.chat.title, step: id, workflow: $0.chat.workflow, picture: next.picture, seconds: next.seconds, at: next.at ?? ""))
            $0.says("The next draft is ready.")
        }
        return step
    }
}

private extension Sample.Talk {
    mutating func hears(_ words: String, files: [String] = []) {
        items.append(.person(Said(id: "new:\(items.count)", text: words, files: files, at: Sample.ago(0))))
        chat.last = Sample.ago(0)
    }
    /// The agent has said something, and is done: it waits for the person again, or it is over
    mutating func says(_ words: String) {
        items.append(.agent(Said(id: "new:\(items.count)", text: words, at: Sample.ago(0))))
        let its: (Chat.State, Tone, String) = waits == nil ? (.idle, .over, "Done") : (.waiting, .yours, "Your turn")
        (chat.state, chat.doing, chat.since, chat.last) = (its.0, nil, Sample.ago(0), Sample.ago(0))
        if chat.workflow != nil { (chat.workflow!.tone, chat.workflow!.word) = (its.1, its.2) }
    }
    mutating func works(_ doing: String) {
        (chat.state, chat.doing, chat.since) = (.working, doing, Sample.ago(0))
        if chat.workflow != nil { (chat.workflow!.tone, chat.workflow!.word) = (.agent, "Working") }
    }

    private func question(_ id: String) -> (at: Int, is: Question, may: Bool)? {
        for (i, x) in items.enumerated() {
            if case .question(let q) = x, q.id == id { return (i, q, false) }
            if case .permission(let q) = x, q.id == id { return (i, q, true) }
        }
        return nil
    }
    /// The answer as it is read
    func answer(_ request: String, _ with: JSON) -> String? {
        guard let q = question(request)?.is, q.answered == nil else { return nil }
        let all = [q] + q.more
        func label(_ id: String) -> String { all.flatMap(\.choices).first { $0.id == id }?.label ?? id }
        if let words = with["words"]?.string { return words }
        if let one = with["choice"]?.string { return label(one) }
        return all.compactMap { with["answers"]?[$0.id]?.list?.compactMap(\.string).map(label).joined(separator: ", ") }.joined(separator: "; ")
    }
    mutating func answers(_ request: String, _ its: String) {
        guard let (at, had, may) = question(request) else { return }
        var q = had
        q.answered = q.secret ? "" : its
        items[at] = may ? .permission(q) : .question(q)
    }
}

/// The way to them
final class SampleWire: Wire {
    private let home: SampleHome
    private let ear: any LinkListener
    private struct Watch {
        let place: SamplePlace, id, what, chat: String
        var had: [Item]
        var seq = 1
    }
    private var watches: [String: Watch] = [:]
    /// What the agents do, by their chats
    private var busy: [String: Task<Void, Never>] = [:]
    private var opened: [String: Data] = [:]
    private var isClosed = false

    init(_ home: SampleHome, _ ear: any LinkListener) {
        (self.home, self.ear) = (home, ear)
        home.wire = self
        ear.room(SampleRoom(home))
        for place in home.places where place.isOn { ear.opened(place.id) }
    }

    func close() {
        isClosed = true
        busy.values.forEach { $0.cancel() }
    }

    func send(_ frame: Frame, to computer: String) {
        guard !isClosed, case .text(let text) = frame, let m = JSON(text), let kind = m["t"]?.string, let place = home.places.first(where: { $0.id == computer }) else { return }
        let id = m["id"]?.string ?? "", what = m["what"]?.string ?? "", with = m["with"] ?? [:]
        switch kind {
        case "hello":
            say(["t": "hello", "v": home.scene.contains("older") ? 0 : home.scene.contains("newer") ? 2 : 1, "machine": ["id": .string(computer), "name": .string(place.name)],
                 "rights": home.joined?.rights.map(JSON.string), "products": .string(PRODUCT), "files": ["each": 100_000_000, "count": 10]], place)
        case "watch":
            let chat = with["chat"]?.string ?? ""
            guard let items = place.shown(what, chat) else { return say(["t": "error", "id": .string(id), "error": ["code": "gone", "words": .string(W.goneChat)]], place) }
            watches["\(computer) \(id)"] = Watch(place: place, id: id, what: what, chat: chat, had: items)
            say(["t": "now", "id": .string(id), "seq": 1, "state": ["items": JSON(encoding: items)]], place)
        case "unwatch": watches["\(computer) \(id)"] = nil
        case "file": piece(of: id, m["from"]?.int ?? 0, m["to"]?.int ?? 0, place)
        case "do":
            var answer: JSON = ["t": "done", "id": .string(id)]
            do { answer["ok"] = try does(what, with, place) } catch {
                let why = error as? Refused ?? Refused(code: "failed")
                answer["error"] = ["code": .string(why.code), "words": .string(why.words)]
            }
            changed()
            say(answer, place)
        default: break
        }
    }

    private func say(_ m: JSON, _ place: SamplePlace) { if !isClosed { ear.came(.text(m.text), from: place.id) } }

    private func does(_ what: String, _ with: JSON, _ place: SamplePlace) throws -> JSON {
        home.heard(["to": .string(place.name), "what": .string(what), "with": with])
        switch what {
        case "file.open": return try open(with["path"]?.string ?? "")
        case "push.on": if let key = Data(b64: with["p256dh"]?.string), let auth = Data(b64: with["auth"]?.string) { home.rings(RingKeys.Theirs(key: key, auth: auth)) }
        case "live.on": if with["runs"]?.bool == true { home.tells() }
        case "chat.send" where home.scene.contains("refuses"): throw Refused(code: "failed", words: "The agent isn't signed in on \(place.name) any more. Sign in there, then send it again.")
        case "chat.stop": busy.removeValue(forKey: with["chat"]?.string ?? "")?.cancel()
        default: break
        }
        return try place.does(what, with) { chat, doing, then in
            busy[chat]?.cancel()
            place.change(chat) { $0.works(doing) }
            busy[chat] = Task { [weak self] in
                guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
                place.change(chat, then)
                self?.changed()
            }
        }
    }

    /// What is new goes to whatever watches it
    fileprivate func changed() {
        for (key, watch) in watches {
            let now = watch.place.shown(watch.what, watch.chat) ?? [], had = Dictionary(watch.had.map { ($0.id, $0) }) { a, _ in a }, there = Set(now.map(\.id))
            let new = now.filter { had[$0.id] != $0 }, gone = watch.had.map(\.id).filter { !there.contains($0) }
            if new.isEmpty, gone.isEmpty { continue }
            (watches[key]!.had, watches[key]!.seq) = (now, watch.seq + 1)
            say(["t": "change", "id": .string(watch.id), "seq": .number(Double(watch.seq + 1)), "set": JSON(encoding: new), "gone": .list(gone.map(JSON.string))], watch.place)
        }
    }

    // ---------- its films ----------

    /// Every film of the sample is one of the example's (Resources/Example), by the number of its draft. Pictures and texts are drawn (`Files.drawn`)
    private func open(_ path: String) throws -> JSON {
        let k = path.split(separator: "v00").last.flatMap { $0.first?.wholeNumberValue } ?? 1
        guard Kinds.isFilm(path), let film = ExampleComputer.file("film-v00\((k - 1) % 3 + 1).mp4") else { throw Refused(code: "gone") }
        if opened[path] == nil { opened[path] = try Data(contentsOf: film, options: .mappedIfSafe) }
        return ["file": .string(path), "bytes": .number(Double(opened[path]!.count)), "kind": "video/mp4", "width": 640, "height": 360, "seconds": 12]
    }

    private func piece(of id: String, _ from: Int, _ to: Int, _ place: SamplePlace) {
        guard let all = opened[id], from >= 0, from <= to, from < all.count else { return say(["t": "error", "id": .string(id), "error": ["code": "gone"]], place) }
        var frame = Data([UInt8(id.utf8.count)]) + Data(id.utf8)
        withUnsafeBytes(of: UInt64(from).bigEndian) { frame.append(contentsOf: $0) }
        frame += all[from...min(to, all.count - 1)]
        ear.came(.bytes(frame), from: place.id)
    }
}

/// The workspace between them. It has no copies, takes every file, and passes nothing on
private final class SampleRoom: Room {
    private let home: SampleHome

    init(_ home: SampleHome) {
        self.home = home
        super.init(workspace: home.joined?.id ?? "", session: UUID().uuidString, service: URL(string: "https://sample.invalid")!, ahead: 0, rights: home.joined?.rights, computers: home.places.map { Present(id: $0.id, name: $0.name, here: $0.isOn, since: $0.isOn ? nil : $0.since) })
    }

    override func read(_ of: [String], after: Int = 0) async throws -> [Row] { [] }
    override func ask(_ what: String, _ with: JSON? = nil) async throws -> JSON {
        home.heard(["to": "workspace", "what": .string(what), "with": with])
        return what == "file.put" ? ["until": .number(milliseconds() + 3600e3), "up": .list([])] : [:]
    }
}

/// Whoever puts photos and files up: they are there a moment later
final class SampleCarrier: Carries {
    var heard: ((Carried) -> Void)?
    var woke: (() async -> Void)?
    private var under: Set<String> = []

    func put(_ file: URL, _ request: URLRequest, atOnce: Bool) {
        // `…/from-phones/FILE/PART`
        let name = request.url!.pathComponents.suffix(2).joined(separator: "/")
        under.insert(name)
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            if under.remove(name) != nil { heard?(.ended(name, 201)) }
        }
    }
    func names() async -> Set<String> { under }
    var isBusy: Bool { !under.isEmpty }
    func leave() {}
    func stop(_ file: String) { under = under.filter { !$0.hasPrefix(file) } }
}

extension RingKeys {
    /// What a computer has of them, to seal a notification that only this phone can read (RFC 8291). As crates/ensemble-host does it
    nonisolated struct Theirs {
        let key, auth: Data

        func seal(_ notice: JSON) throws -> String {
            let own = P256.KeyAgreement.PrivateKey(), salt = Data.random(16), half = own.publicKey.x963Representation
            let secret = try own.sharedSecretFromKeyAgreement(with: .init(x963Representation: key))
                .hkdfDerivedSymmetricKey(using: SHA256.self, salt: auth, sharedInfo: Data("WebPush: info\0".utf8) + key + half, outputByteCount: 32)
            nonisolated func part(_ name: String, _ count: Int) -> SymmetricKey { HKDF<SHA256>.deriveKey(inputKeyMaterial: secret, salt: salt, info: Data("Content-Encoding: \(name)\0".utf8), outputByteCount: count) }
            let sealed = try AES.GCM.seal(notice.data + [2], using: part("aes128gcm", 16), nonce: .init(data: part("nonce", 12).withUnsafeBytes { Data($0) }))
            return (salt + [0, 0, 16, 0, 65] + half + sealed.ciphertext + sealed.tag).b64
        }
    }
}
#endif
