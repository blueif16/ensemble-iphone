import Foundation

/// Whose something is. What a computer shows is known on this phone by that computer's id before its own, `DEVICE/ID`: its chats, projects,
/// workflows, questions, files. So two computers' chats of the same id are two everywhere here, in the lists, in what waits to go out and in what
/// is kept, and each says by itself where it is. Only Phone takes them in and hands them out.
nonisolated enum Far {
    /// The id of the computer that this is on, or nothing (an empty one).
    static func placeOf(_ id: String?) -> String { split(id)?.device ?? "" }

    /// The id as that computer has it.
    static func bare(_ id: String) -> String { split(id)?.id ?? id }

    /// An id of the computer `device`, as this phone knows it.
    static func far(_ device: String, _ id: String) -> String { id.isEmpty ? id : "\(device)/\(id)" }

    private static func split(_ id: String?) -> (device: String, id: String)? {
        guard let id, let cut = id.utf8.index(id.startIndex, offsetBy: 32, limitedBy: id.endIndex), cut < id.endIndex, id.utf8[cut] == 47,
              id.utf8[..<cut].allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return (String(id[..<cut]), String(id[id.utf8.index(after: cut)...]))
    }

    /// What a computer says, of the things it shows
    static func message(_ device: String, _ m: Message) -> Message {
        switch m {
        case .now(let id, let seq, let state): .now(id: id, seq: seq, state: Things(items: things(device, state.items), earlier: state.earlier))
        case .change(let id, let seq, let set, let gone): .change(id: id, seq: seq, set: things(device, set), gone: gone.map { far(device, $0) })
        case .text(let id, let seq, let item, let at, let add): .text(id: id, seq: seq, item: far(device, item), at: at, add: add)
        default: m
        }
    }

    /// The things that a computer shows (Messages.swift). A workflow's `project` is a name, not an id.
    static func things(_ device: String, _ all: [Item]) -> [Item] { all.map { thing(device, $0) } }

    static func thing(_ device: String, _ x: Item) -> Item {
        nonisolated func to(_ id: inout String) { id = far(device, id) }
        nonisolated func to(_ id: inout String?) { id = id.map { far(device, $0) } }
        switch x {
        case .step(var y): to(&y.id); to(&y.chat); return .step(y)
        case .question(var y): to(&y.id); to(&y.chat); return .question(y)
        case .permission(var y): to(&y.id); to(&y.chat); return .permission(y)
        case .stopped(var y): to(&y.id); to(&y.chat); return .stopped(y)
        case .paused(var y): to(&y.id); to(&y.chat); return .paused(y)
        case .plan(var y): to(&y.id); to(&y.chat); return .plan(y)
        case .finished(var y): to(&y.id); to(&y.chat); return .finished(y)
        case .card(var y): to(&y.id); to(&y.chat); return .card(y)
        case .post(var y): to(&y.id); to(&y.chat); to(&y.post); return .post(y)
        case .run(var y): to(&y.id); return .run(y)
        case .project(var y): to(&y.id); return .project(y)
        case .chat(var y): to(&y.id); to(&y.project); return .chat(y)
        case .workflow(var y): to(&y.id); return .workflow(y)
        case .person(var y): to(&y.id); return .person(y)
        case .agent(var y): to(&y.id); return .agent(y)
        case .notice(var y): to(&y.id); return .notice(y)
        case .work(var y): to(&y.id); return .work(y)
        case .shown(var y): to(&y.id); return .shown(y)
        case .machine(var y):
            to(&y.id)
            for i in y.instances.indices { to(&y.instances[i].id) }
            return .machine(y)
        case .asked(var y): to(&y.id); to(&y.msg.thread_id); return .asked(y)
        case .file(var y): to(&y.id); return .file(y)
        case .root(var y): to(&y.id); to(&y.path); to(&y.chat); to(&y.project); return .root(y)
        }
    }

    // Where a command names something of the computer's
    private static let names = ["chat", "project", "request", "post", "workflow", "agent", "id"]

    /// The computer that a command is for, by what it names.
    static func placeIn(_ with: JSON?) -> String { names.lazy.map { placeOf(with?[$0]?.string) }.first { !$0.isEmpty } ?? "" }

    /// The command as that computer takes it.
    static func asked(_ with: JSON?) -> JSON? {
        guard case .object(var o)? = with else { return with }
        for (k, v) in o {
            if names.contains(k), let id = v.string { o[k] = .string(bare(id)) }
            if k == "answers", let all = v.object { o[k] = .object(Dictionary(all.map { (bare($0), $1) }) { $1 }) }
        }
        return .object(o)
    }

    /// What it gave for a command.
    static func given(_ device: String, _ what: String, _ ok: JSON) -> JSON {
        nonisolated func to(_ x: JSON, _ keys: String...) -> JSON {
            var x = x
            for k in keys { if let id = x[k]?.string { x[k] = .string(far(device, id)) } }
            return x
        }
        nonisolated func list(_ k: String) -> JSON {
            var x = ok
            x[k] = .list((ok[k]?.list ?? []).map { to($0, "id", "folder") })
            return x
        }
        return switch what {
        case "file.open": to(ok, "file")
        case "project.list": list("projects")
        case "workflow.list": list("workflows")
        default: to(ok, "chat")
        }
    }
}
