import Foundation

// What the computers' state means to the app (phone/state.js). The only place that knows how `inbox`, `chats` and `chat` are laid out.

nonisolated extension [Item] {
    /// What waits for the person, the newest first: as the window's Inbox has it, a plan to read and a workflow that is finished too
    func waiting(at present: Date = .now) -> [InboxItem] { compactMap { $0.waiting(at: present) }.newest(by: \.at) }

    var chats: [Chat] { compactMap { if case .chat(let c) = $0 { c } else { nil } } }
    var projects: [Project] { compactMap { if case .project(let p) = $0 { p } else { nil } } }
    var machines: [Machine] { compactMap { if case .machine(let m) = $0 { m } else { nil } } }
    var asked: [Asked] { compactMap { if case .asked(let a) = $0 { a } else { nil } } }
}

nonisolated extension Array {
    /// What has no time comes last. In the order they had, where the time is the same.
    func newest(by at: (Element) -> String?) -> [Element] {
        let times = map { date(at($0)) ?? .distantPast }
        return indices.sorted { times[$0] != times[$1] ? times[$0] > times[$1] : $0 < $1 }.map { self[$0] }
    }
}

private nonisolated extension Item {
    func waiting(at present: Date) -> InboxItem? {
        nonisolated func turn(_ chip: Chip?, _ title: String, _ line: String, _ button: String? = nil, tone: Status.Tone = .turn, kind: Status.Kind? = nil) -> Status {
            Status(chip: chip, tone: tone, kind: kind, title: title, line: line, button: button)
        }
        switch self {
        case .step(let x):
            let st = status(x.workflow, Turn(state: .waiting, since: x.at), at: present) ?? turn(nil, W.question, "", W.answer, kind: .question)
            var y = InboxItem(id: x.id, kind: .step, chat: x.chat, title: x.title, at: x.at, workflow: x.workflow, status: st)
            y.step = x.workflow?.steps.flat.first { $0.id == x.step } ?? st.waits ?? st.step
            (y.picture, y.seconds) = (x.picture, x.seconds)
            return y
        case .question(let x): return asks(x, .question, present)
        case .permission(let x): return asks(x, .permission, present)
        case .stopped(let x): return rests(x, .stopped, present)
        case .paused(let x): return rests(x, .paused, present)
        case .plan(let x):
            return InboxItem(id: x.id, kind: .plan, chat: x.chat, title: x.title, at: x.at, workflow: x.workflow, status: turn(Chip(tone: .yours, word: W.approve), W.plan, x.words, W.read, kind: .plan))
        case .finished(let x):
            // The last thing it made, and how it opens: "Look", for a film, a picture or a text (moment.rs `finished`, words.rs `LOOK`)
            let made = x.workflow?.steps.flat.last { $0.status != .skipped && $0.show?.isEmpty == false }
            let button = made == nil ? W.open : W.look
            var st = status(x.workflow, Turn(state: .idle), at: present)
            if st?.tone == .over { st?.button = button } else {
                st = turn(Chip(tone: .over, word: W.finished), W.isFinished(x.workflow?.project.isEmpty == false ? x.workflow!.project : x.title), W.everyStepDone, button, tone: .over)
            }
            return InboxItem(id: x.id, kind: .finished, chat: x.chat, title: x.title, at: x.at, workflow: x.workflow, step: made?.rounds.isEmpty == false ? made : nil, status: st!)
        case .card(let x):
            return InboxItem(id: x.id, kind: .card, chat: x.chat, title: x.title, at: x.at, workflow: x.workflow, offer: x.offer, status: turn(Chip(tone: .yours, word: W.yourTurn), x.words, x.line, W.openChat))
        case .post(let x):
            // One that goes out by itself is nobody's turn and has no chip, as in the window
            let chip = switch x.stands {
            case .goes: Chip(tone: .held, word: "")
            case .waits: Chip(tone: .yours, word: W.publish)
            case .failed: Chip(tone: .broke, word: W.notOut)
            }
            let st = turn(chip, x.words, x.line, x.stands == .goes ? W.stop : W.openChat, tone: x.stands == .goes ? .work : x.stands == .waits ? .turn : .stop)
            return InboxItem(id: x.id, kind: .post, chat: x.chat, title: x.title, at: x.at, picture: x.picture, stands: x.stands, post: x.post, status: st)
        case .run(let x):
            return InboxItem(id: x.id, kind: .run, title: x.title, at: x.at, status: turn(Chip(tone: .yours, word: W.yourTurn), x.words, x.line))
        default: return nil
        }
    }

    func asks(_ x: Question, _ kind: InboxItem.Kind, _ present: Date) -> InboxItem {
        let may = kind == .permission
        let st = status(x.workflow, Turn(state: .waiting, since: x.at, why: x.words, question: .init(words: x.words, permission: may)), at: present)
            ?? Status(tone: .turn, kind: .question, permission: may, title: may ? W.permission : W.question, line: x.words, button: W.answer)
        return InboxItem(id: x.id, kind: kind, chat: x.chat, title: x.title ?? "", at: x.at ?? "", workflow: x.workflow, step: st.waits ?? st.step, question: x, status: st)
    }

    func rests(_ x: Rest, _ kind: InboxItem.Kind, _ present: Date) -> InboxItem {
        let paused = kind == .paused
        let st = status(x.workflow, Turn(state: paused ? .paused : .stopped, since: x.at, why: x.words), at: present)
            ?? Status(tone: .stop, kind: .question, paused: paused, title: paused ? W.paused : W.stopped, line: x.words, button: paused ? W.carryOn : W.fix)
        return InboxItem(id: x.id, kind: kind, chat: x.chat, title: x.title, at: x.at, workflow: x.workflow, step: st.waits ?? st.step, status: st)
    }
}

/// The computers' files, and what they are reached by: where each project's folder is and where each chat works. A project the files don't name by its
/// id (a workflow's own) has its folder from `project.list` (`listed`).
nonisolated struct Folders: Equatable, Sendable {
    private nonisolated struct File: Equatable {
        var path: String
        var size: Double
    }

    private(set) var project: [String: String] = [:]
    private(set) var chat: [String: String] = [:]
    private var files: [File] = []
    /// What is in the folders that a screen has asked for
    private(set) var open: [String: [ProjectFile]] = [:]
    // Made of the above once, because there can be tens of thousands of files: the folders as they are compared, and which files lie right in a folder, by
    // their places in `files`
    private var projectAt: [String: String] = [:]
    private var chatAt: [String: String] = [:]
    private var own: [String: [Int]] = [:]

    /// `computers`: what each of them has said of its files. `open`: the folders whose files are wanted
    init(_ computers: [[Item]] = [], listed: [Project] = [], open: Set<String> = []) {
        for x in computers.joined() {
            if case .file(let f) = x {
                let at = Self.norm(f.id)
                if let cut = at.utf8.lastIndex(of: 47) { own[String(at[..<cut]), default: []].append(files.count) }
                files.append(File(path: f.id, size: f.size))
            }
            guard case .root(let r) = x, r.how == .folder else { continue }
            if let p = r.project, !p.isEmpty, project[p] == nil { project[p] = r.path }
            if let c = r.chat, !c.isEmpty, chat[c] == nil { chat[c] = r.path }
        }
        for p in listed { if let folder = p.folder, !folder.isEmpty, project[p.id] == nil { project[p.id] = folder } }
        (projectAt, chatAt) = (project.mapValues(Self.norm), chat.mapValues(Self.norm))
        for folder in open { self.open[folder] = inside(folder) }
    }

    /// The same, behind the main actor
    @concurrent static func made(_ computers: [[Item]], listed: [Project], open: Set<String>) async -> Folders { Folders(computers, listed: listed, open: open) }

    static func == (a: Folders, b: Folders) -> Bool { a.project == b.project && a.chat == b.chat && a.open.keys == b.open.keys && a.files == b.files }

    /// A path of the computer's, to compare: one kind of slash, no slash at the end, and Windows' paths as they are spelt any way
    private static func norm(_ path: String?) -> String {
        var out = [UInt8]()
        for b in (path ?? "").lowercased().utf8 {
            let b = b == 92 ? 47 : b
            if b != 47 || out.last != 47 { out.append(b) }
        }
        if out.last == 47 { out.removeLast() }
        return String(decoding: out, as: UTF8.self)
    }

    private static func within(_ path: String, _ root: String) -> Bool { path == root || (path.utf8.starts(with: root.utf8) && path.utf8.dropFirst(root.utf8.count).first == 47) }

    /// The project a chat is in: the one the computer says (its core says it by folder, as its Projects page has it); else, for a computer that doesn't
    /// yet, the one whose folder holds the chat's folder (the deepest); else the project its workflow made, by its name.
    func project(of c: Chat, _ all: [Project]) -> String? {
        if let its = c.project, !its.isEmpty { return its }
        if let at = chatAt[c.id], !at.isEmpty {
            var (deepest, length): (String?, Int) = (nil, 0)
            for p in all {
                guard let root = projectAt[p.id], root.utf16.count > length, Self.within(at, root) else { continue }
                (deepest, length) = (p.id, root.utf16.count)
            }
            if let deepest { return deepest }
        }
        guard let made = c.workflow?.project, !made.isEmpty else { return nil }
        return all.first { $0.title == made && Far.placeOf($0.id) == Far.placeOf(c.id) }?.id
    }

    /// The files in a folder, each with its path from there, in the order the computer has them. Nothing when they are more than `most`
    func inside(_ root: String?, most: Int = .max) -> [ProjectFile]? {
        let r = Self.norm(root)
        if r.isEmpty { return [] }
        let its = own.filter { Self.within($0.key, r) }.flatMap(\.value)
        if its.count > most { return nil }
        let cut = root!.utf16.count - (root!.hasSuffix("/") || root!.hasSuffix("\\") ? 1 : 0) + 1
        return its.sorted().map { n in
            let f = files[n]
            return ProjectFile(path: f.path, size: f.size, rel: String(decoding: f.path.utf16.dropFirst(cut).map { $0 == 92 ? 47 : $0 }, as: UTF16.self))
        }
    }
}

nonisolated enum Agents {
    // Which agent a new chat gets, as a computer names its agents (`machine.agents`) and as `chat.new` takes it. Only for a computer that doesn't
    // send `instances` yet: the three the app knows, without a place.
    private static let ids = ["Claude": "claudeAgent", "Codex": "codex", "Antigravity": "antigravity"]

    /// The agents of a computer that a new chat may be given, each with the id `chat.new` takes and its name with where it runs ("Claude · WSL
    /// (Ubuntu)"), in the order of the desktop's New chat
    static func of(_ m: Machine?, place: String) -> [Choice] {
        guard let m else { return [] }
        if !m.instances.isEmpty {
            return m.instances.map { a in
                let name = a.name.isEmpty ? a.id : a.name
                return Choice(id: a.id, label: a.place.isEmpty ? name : "\(name) · \(a.place)")
            }
        }
        return m.agents.compactMap { a in ids[a].map { Choice(id: Far.far(place, $0), label: a) } }
    }
}
