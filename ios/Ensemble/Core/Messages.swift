import Foundation

// What a message of the computer may hold, field by field, as phone/messages.js has it. Each message goes through here when it arrives, and only
// what is of its kind comes out: words are words, a number is a number. So nothing a computer sends where words belong can become anything else on a
// screen, and one bad item never costs the others.

/// The fields of a thing, each asked for by its kind. A field that is none is left out; without one that a thing needs it is none.
nonisolated struct Fields {
    private let all: [String: JSON]

    init?(_ v: JSON?) {
        guard case .object(let all)? = v else { return nil }
        self.all = all
    }

    func json(_ k: String) -> JSON? { all[k] }
    func words(_ k: String) -> String? { all[k]?.string }
    func text(_ k: String) -> String { all[k]?.string ?? "" }
    func yes(_ k: String) -> Bool { all[k]?.bool ?? false }
    func number(_ k: String) -> Double? { all[k]?.number.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } }
    func count(_ k: String) -> Int? { number(k).flatMap(Int.init(exactly:)) }
    func list(_ k: String) -> [String] { list(k) { $0.string } }
    func list<T>(_ k: String, _ of: (JSON) -> T?) -> [T] { (all[k]?.list ?? []).compactMap(of) }
    func one<T: RawRepresentable<String>>(_ k: String) -> T? { all[k]?.string.flatMap(T.init(rawValue:)) }
    /// The kind of a file, `video/mp4`
    func type(_ k: String) -> String {
        let v = text(k)
        let parts = v.split(separator: "/", omittingEmptySubsequences: false)
        let fits = parts.count == 2 && parts.allSatisfy { !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [95, 46, 43, 45].contains($0) } }
        return fits ? v : "application/octet-stream"
    }
}

nonisolated extension You {
    init?(_ v: JSON?) {
        guard let f = Fields(v) else { return nil }
        self.init(did: f.text("did"), notes: f.count("notes"), first: f.words("first"), at: f.words("at"))
    }
}

nonisolated extension Round {
    init?(_ v: JSON?) {
        guard let f = Fields(v) else { return nil }
        self.init(version: f.text("version"), show: f.words("show"), look: f.words("look"), picture: f.words("picture"), seconds: f.number("seconds"), at: f.words("at"), worked: f.number("worked"), you: You(f.json("you")), passed: Passed(f.json("passed")))
    }
}

nonisolated extension Passed {
    init?(_ v: JSON?) {
        guard let f = Fields(v) else { return nil }
        self.init(why: f.words("why"), at: f.words("at"))
    }
}

nonisolated extension Step {
    /// `levels`: a step may hold steps again, so many levels deep
    init?(_ v: JSON?, levels: Int = 4) {
        guard levels > 0, let f = Fields(v), let id = f.words("id") else { return nil }
        self.init(
            id: id, label: f.text("label"), status: f.one("status") ?? .none, ask: f.words("ask"), questions: f.count("questions"), by: f.words("by"), beside: f.yes("beside"),
            steps: f.list("steps") { Step($0, levels: levels - 1) }, view: f.words("view"), show: f.words("show"), pictures: f.list("pictures"), picture: f.words("picture"),
            since: f.words("since"), worked: f.number("worked"), rounds: f.list("rounds") { Round($0) })
    }
}

nonisolated extension Flow {
    init?(_ v: JSON?) {
        guard let f = Fields(v) else { return nil }
        self.init(id: f.words("id"), project: f.text("project"), from: f.words("from"), steps: f.list("steps") { Step($0) }, tone: f.one("tone"), word: f.words("word"), bad: f.words("bad"), written: f.words("written"))
    }
}

nonisolated extension Question {
    /// `levels`: one question holds the others that belong to it
    init?(_ v: JSON?, levels: Int = 2) {
        guard levels > 0, let f = Fields(v), let id = f.words("id") else { return nil }
        self.init(
            id: id, chat: f.words("chat"), title: f.words("title"), words: f.text("words"), detail: f.words("detail"),
            choices: f.list("choices") { v in Fields(v).flatMap { c in c.words("id").map { Choice(id: $0, label: c.text("label"), about: c.words("about")) } } },
            several: f.yes("several"), own_words: f.yes("own_words"), secret: f.yes("secret"), more: f.list("more") { Question($0, levels: levels - 1) },
            answered: f.words("answered"), workflow: Flow(f.json("workflow")), at: f.words("at"))
    }
}

nonisolated extension Project {
    init?(_ v: JSON?) {
        guard let f = Fields(v), let id = f.words("id") else { return nil }
        self.init(id: id, title: f.text("title"), folder: f.words("folder"), pinned: f.yes("pinned"), last: f.text("last"))
    }
}

nonisolated extension Workflow {
    init?(_ v: JSON?) {
        guard let f = Fields(v), let id = f.words("id") else { return nil }
        self.init(id: id, title: f.text("title"), about: f.words("about"), own: f.yes("own"), pinned: f.yes("pinned"), steps: f.list("steps") { Step($0) })
    }
}

nonisolated extension Asked {
    init?(_ v: JSON?) {
        guard let f = Fields(v), let id = f.words("id"), f.words("topic") == "agent.review", let until = f.number("deadline_ms"), let m = Fields(f.json("msg")), let path = m.words("path") else { return nil }
        let msg = Review(v: m.count("v"), thread_id: m.words("thread_id"), path: path, why: m.text("why"), evidence: m.list("evidence"), deadline_ms: m.number("deadline_ms"), images: m.list("images"), pages: m.list("pages"), card: m.text("card"))
        self.init(id: id, topic: "agent.review", deadline_ms: until, msg: msg)
    }
}

nonisolated extension Item {
    init?(_ v: JSON?) {
        guard let f = Fields(v), let kind = f.words("kind") else { return nil }
        let id = f.words("id")
        let chat = f.words("chat")
        var rest: Rest? {
            guard let id, let chat else { return nil }
            return Rest(id: id, chat: chat, title: f.text("title"), words: f.text("words"), workflow: Flow(f.json("workflow")), at: f.text("at"))
        }
        var said: Said? { id.map { Said(id: $0, text: f.text("text"), files: f.list("files"), grows: f.yes("grows"), at: f.text("at")) } }
        let made: Item? = switch (kind, id, chat) {
        case ("step", let id?, let chat?):
            .step(StepWaits(id: id, chat: chat, title: f.text("title"), step: f.text("step"), workflow: Flow(f.json("workflow")), picture: f.words("picture"), seconds: f.number("seconds"), at: f.text("at")))
        case ("question", _, _): Question(v).map(Item.question)
        case ("permission", _, _): Question(v).map(Item.permission)
        case ("stopped", _, _): rest.map(Item.stopped)
        case ("paused", _, _): rest.map(Item.paused)
        case ("plan", _, _): rest.map(Item.plan)
        case ("finished", _, _): rest.map(Item.finished)
        case ("card", let id?, let chat?):
            .card(Card(id: id, chat: chat, title: f.text("title"), offer: f.text("offer"), card: f.one("card") ?? .question, words: f.text("words"), line: f.text("line"), workflow: Flow(f.json("workflow")), at: f.text("at")))
        case ("post", let id?, let chat?):
            .post(Post(id: id, chat: chat, title: f.text("title"), post: f.text("post"), stands: f.one("stands") ?? .waits, words: f.text("words"), line: f.text("line"), picture: f.words("picture"), at: f.text("at")))
        case ("run", let id?, _):
            .run(Run(id: id, schedule: f.text("schedule"), title: f.text("title"), tool: f.text("tool"), words: f.text("words"), line: f.text("line"), at: f.text("at")))
        case ("project", _, _): Project(v).map(Item.project)
        case ("chat", let id?, _):
            .chat(Chat(
                id: id, title: f.text("title"), agent: f.text("agent"), state: f.one("state") ?? .idle, doing: f.words("doing"), why: f.words("why"), asks: f.one("asks"), since: f.words("since"),
                last: f.text("last"), project: f.words("project"), pinned: f.yes("pinned"), settled: f.yes("settled"), snoozed: f.words("snoozed"), workflow: Flow(f.json("workflow"))))
        case ("workflow", _, _): Flow(v).map(Item.workflow)
        case ("person", _, _): said.map(Item.person)
        case ("agent", _, _): said.map(Item.agent)
        case ("notice", _, _): said.map(Item.notice)
        case ("work", let id?, _): .work(Work(id: id, steps: f.list("steps"), seconds: f.number("seconds"), at: f.text("at")))
        case ("shown", let id?, _):
            .shown(Shown(id: id, view: f.text("view"), show: f.text("show"), pictures: f.list("pictures"), picture: f.words("picture"), seconds: f.number("seconds"), note: f.words("note"), at: f.text("at")))
        case ("machine", let id?, _):
            .machine(Machine(id: id, name: f.text("name"), system: f.text("system"), graphics: f.words("graphics"), agents: f.list("agents"), instances: f.list("instances") { v in
                Fields(v).flatMap { a in a.words("id").map { Instance(id: $0, name: a.text("name"), place: a.text("place")) } }
            }))
        case ("asked", _, _): Asked(v).map(Item.asked)
        case ("file", let id?, _): f.number("size").map { .file(FileEntry(id: id, size: $0)) }
        case ("root", let id?, _):
            f.words("path").map { .root(Root(id: id, path: $0, how: f.one("how") ?? .folder, project: f.words("project"), chat: chat)) }
        default: nil
        }
        guard let made else { return nil }
        self = made
    }
}

nonisolated extension Things {
    init?(_ v: JSON?) {
        guard let f = Fields(v) else { return nil }
        self.init(items: f.list("items") { Item($0) }, earlier: f.count("earlier"))
    }
}

nonisolated extension Refused {
    init?(_ v: JSON?) {
        guard let f = Fields(v) else { return nil }
        let code = f.text("code")
        self.init(code: ["stale", "not_allowed", "gone", "unknown", "away", "failed"].contains(code) ? code : "failed", words: f.text("words"))
    }
}

nonisolated extension Takes {
    init?(_ v: JSON?) {
        guard let f = Fields(v), let each = f.count("each"), let count = f.count("count") else { return nil }
        self.init(each: each, count: count)
    }
}

/// One message of a computer
nonisolated enum Message: Hashable, Sendable {
    case hello(Hello)
    /// `ok` is of the kind that was asked for: `Answers`
    case done(id: String, ok: JSON?, error: Refused?)
    case now(id: String, seq: Int, state: Things)
    case change(id: String, seq: Int, set: [Item], gone: [String])
    case text(id: String, seq: Int, item: String, at: Int, add: String)
    case error(id: String?, Refused)

    nonisolated struct Hello: Codable, Hashable, Sendable {
        var v: Int
        var machine = Device(id: "", name: "")
        var rights = "look"
        var products = ""
        /// What it takes of photos and files with a message. Nothing: none
        var files: Takes?
    }

    /// Nothing when it is none
    init?(_ json: String) {
        let v = JSON(json)
        guard let f = Fields(v) else { return nil }
        let id = f.words("id")
        let seq = f.count("seq")
        switch (f.words("t"), id, seq) {
        case ("hello", _, _):
            guard let v = f.count("v") else { return nil }
            let m = Fields(f.json("machine"))
            self = .hello(Hello(v: v, machine: Device(id: m?.text("id") ?? "", name: m?.text("name") ?? ""), rights: rightsOf(f.words("rights")), products: f.text("products"), files: Takes(f.json("files"))))
        case ("done", let id?, _): self = .done(id: id, ok: f.json("ok"), error: Refused(f.json("error")))
        case ("now", let id?, let seq?):
            guard let state = Things(f.json("state")) else { return nil }
            self = .now(id: id, seq: seq, state: state)
        case ("change", let id?, let seq?): self = .change(id: id, seq: seq, set: f.list("set") { Item($0) }, gone: f.list("gone"))
        case ("text", let id?, let seq?):
            guard let item = f.words("item"), let at = f.count("at"), let add = f.words("add") else { return nil }
            self = .text(id: id, seq: seq, item: item, at: at, add: add)
        case ("error", _, _): self = .error(id: id, Refused(f.json("error")) ?? Refused(code: "failed"))
        default: return nil
        }
    }
}

/// What this phone may do: `look`, `take_part` or `everything`
nonisolated func rightsOf(_ words: String?) -> String { ["look", "take_part", "everything"].contains(words) ? words! : "look" }

/// What the workspace says by itself
nonisolated enum News {
    /// Which of this phone's notifications still hold
    case holds([String])
    /// How much of a file under review is there
    case file(String, up: Int, pieces: Int)

    init?(_ v: JSON?) {
        guard let f = Fields(v) else { return nil }
        switch (f.words("t"), f.words("file")) {
        case ("holds", _): self = .holds(f.list("rings"))
        case ("file", let file?): self = .file(file, up: f.count("up") ?? 0, pieces: f.count("pieces") ?? 0)
        default: return nil
        }
    }
}

// ---------- what a command gave ----------

/// What `file.open` gave
nonisolated struct OpenedFile: Codable, Hashable, Sendable {
    var file: String
    var bytes: Int
    var kind = "application/octet-stream"
    var width: Double?
    var height: Double?
    var seconds: Double?

    init?(_ v: JSON?) {
        guard let f = Fields(v), let file = f.words("file"), let bytes = f.count("bytes") else { return nil }
        (self.file, self.bytes, kind, width, height, seconds) = (file, bytes, f.type("kind"), f.number("width"), f.number("height"), f.number("seconds"))
    }
}

nonisolated enum Answers {
    /// What a command gave, or nothing when it isn't what this command gives. Of a command that gives nothing here: an empty one.
    static func answer(_ what: String, _ ok: JSON?) -> JSON? {
        guard let f = Fields(ok) else { return ["file.open", "workflow.list", "project.list", "chat.new", "workflow.run", "step.approve", "step.send", "push.key", "device.invite", "device.list", "file.put"].contains(what) ? nil : [:] }
        nonisolated func need(_ k: String) -> JSON? { f.words(k).map { [k: .string($0)] } }
        switch what {
        case "file.open": return OpenedFile(ok).map(JSON.init(encoding:))
        case "workflow.list": return ["workflows": JSON(encoding: f.list("workflows") { Workflow($0) })]
        // The projects as the desktop's Projects page has them, each with its folder, the newest first
        case "project.list": return ["projects": JSON(encoding: f.list("projects") { Project($0) })]
        case "chat.new", "workflow.run": return need("chat")
        case "step.approve", "step.send": return ["step": Step(f.json("step")).map(JSON.init(encoding:))]
        case "push.key": return need("key")
        // Which parts of a file from here the service has, and until when it keeps them
        case "file.put": return f.number("until").map { ["until": .number($0), "up": .list(f.list("up") { $0.int }.map { .number(Double($0)) })] }
        // A number for a new device (agent-api `Invitation`), and the devices there are, by which this phone sees that it came. `shown`: how the
        // number stands, with why in `over` when it is good for nothing any more
        case "device.invite":
            guard let k = f.number("invitation"), let number = f.words("number"), let link = f.words("link"), let until = f.words("until") else { return nil }
            return ["invitation": .number(k), "number": .string(number), "link": .string(link), "until": .string(until)]
        case "device.list":
            let devices = f.list("devices") { v in Fields(v).flatMap { d in d.words("id").map { JSON.object(["id": .string($0), "name": .string(d.text("name"))]) } } }
            let shown = Fields(f.json("shown")).flatMap { s -> JSON? in
                guard let k = s.number("invitation") else { return nil }
                return ["invitation": .number(k), "ended": Fields(s.json("ended")).map { ["over": $0.words("over").map(JSON.string)] }]
            }
            return ["devices": .list(devices), "shown": shown]
        // Which of the runs that this phone named are over
        case "live.runs": return ["over": .list(f.list("over").map(JSON.string))]
        default: return [:]
        }
    }
}

// ---------- what a computer wrote into the cloud (Copies.swift; crates/ensemble-host/src/copies: chats.rs, `Told` and `Head`; chosen.rs, `Listed`, here `KeptChats`) ----------

/// Where something sealed lies: `file`, sealed with the workspace's key of `epoch`, behind `head`
nonisolated struct Lies: Hashable, Sendable {
    var file: String
    var epoch: Int
    var head: String
    var bytes: Int

    init?(_ f: Fields) {
        guard let file = f.words("file"), let epoch = f.count("epoch"), let head = f.words("head"), let bytes = f.count("bytes") else { return nil }
        (self.file, self.epoch, self.head, self.bytes) = (file, epoch, head, bytes)
    }
}

/// A file under review, or `kept` there by the person. `small`: its smaller picture or first frame; `before`: the version before it, until this one is all there
nonisolated struct ShownFile: Hashable, Sendable {
    var path: String
    var named: [String]
    var kept: Bool
    var lies: Lies
    var kind: String
    var width: Double?
    var height: Double?
    var seconds: Double?
    var sha256: String
    var small: Lies?
    /// At most one
    var before: [ShownFile]

    init?(_ v: JSON?, levels: Int = 2) {
        guard levels > 0, let f = Fields(v), let path = f.words("path"), let lies = Lies(f) else { return nil }
        (self.path, named, kept, self.lies, kind, sha256) = (path, f.list("named"), f.yes("kept"), lies, f.type("kind"), f.text("sha256"))
        (width, height, seconds) = (f.number("width"), f.number("height"), f.number("seconds"))
        small = Fields(f.json("small")).flatMap(Lies.init)
        before = ShownFile(f.json("before"), levels: levels - 1).map { [$0] } ?? []
    }
}

/// One of the three lists, or a turn of a chat
nonisolated struct Told: Sendable {
    var v: Double
    var items: [Item]

    init?(_ v: JSON?) {
        guard let f = Fields(v), let at = f.number("v") else { return nil }
        (self.v, items) = (at, f.list("items") { Item($0) })
    }
}

/// What stands at the head of a chat. `turns`: each with when it was written
nonisolated struct Head: Sendable {
    var v: Double
    var files: [ShownFile]
    var phone: (items: [Item], turns: [Int: Double])?

    init?(_ v: JSON?) {
        guard let f = Fields(v), let at = f.number("v") else { return nil }
        (self.v, files) = (at, f.list("files") { ShownFile($0) })
        phone = Fields(f.json("phone")).map { p in
            let turns = (p.json("turns")?.object ?? [:]).compactMap { k, w -> (Int, Double)? in
                guard !k.isEmpty, k.utf8.allSatisfy({ (48...57).contains($0) }), let k = Int(k), let at = w[0]?.number, at >= 0 else { return nil }
                return (k, at)
            }
            return (p.list("items") { Item($0) }, Dictionary(turns) { $1 })
        }
    }
}

/// The chats that the person keeps there or that have a file there, also where chats don't go up by themselves
nonisolated struct KeptChats: Sendable {
    var v: Double
    var chats: [(card: Chat, files: [ShownFile])]

    init?(_ v: JSON?) {
        guard let f = Fields(v), let at = f.number("v") else { return nil }
        self.v = at
        chats = f.list("chats") { x in
            guard let x = Fields(x), var card = x.json("card") else { return nil }
            card["kind"] = "chat"
            guard case .chat(let its)? = Item(card) else { return nil }
            return (its, x.list("files") { ShownFile($0) })
        }
    }
}
