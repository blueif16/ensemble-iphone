import Foundation

nonisolated extension Item {
    var kind: String { parts.kind }
    /// Asked for thousands at a time, so without a box around each
    var id: String {
        switch self {
        case .step(let x): x.id
        case .question(let x), .permission(let x): x.id
        case .stopped(let x), .paused(let x), .plan(let x), .finished(let x): x.id
        case .card(let x): x.id
        case .post(let x): x.id
        case .run(let x): x.id
        case .project(let x): x.id
        case .chat(let x): x.id
        case .workflow(let x): x.id ?? "workflow" // a chat has one, which a computer calls so
        case .person(let x), .agent(let x), .notice(let x): x.id
        case .work(let x): x.id
        case .shown(let x): x.id
        case .machine(let x): x.id
        case .asked(let x): x.id
        case .file(let x): x.id
        case .root(let x): x.id
        }
    }

    /// The chat that a thing of the inbox is in
    var chat: String? {
        switch self {
        case .step(let x): x.chat
        case .question(let x), .permission(let x): x.chat
        case .stopped(let x), .paused(let x), .plan(let x), .finished(let x): x.chat
        case .card(let x): x.chat
        case .post(let x): x.chat
        default: nil
        }
    }

    private var parts: (kind: String, is: any Encodable) {
        switch self {
        case .step(let x): ("step", x)
        case .question(let x): ("question", x)
        case .permission(let x): ("permission", x)
        case .stopped(let x): ("stopped", x)
        case .paused(let x): ("paused", x)
        case .plan(let x): ("plan", x)
        case .finished(let x): ("finished", x)
        case .card(let x): ("card", x)
        case .post(let x): ("post", x)
        case .run(let x): ("run", x)
        case .project(let x): ("project", x)
        case .chat(let x): ("chat", x)
        case .workflow(let x): ("workflow", x)
        case .person(let x): ("person", x)
        case .agent(let x): ("agent", x)
        case .notice(let x): ("notice", x)
        case .work(let x): ("work", x)
        case .shown(let x): ("shown", x)
        case .machine(let x): ("machine", x)
        case .asked(let x): ("asked", x)
        case .file(let x): ("file", x)
        case .root(let x): ("root", x)
        }
    }
}

/// As it stands in a message: `kind` beside its fields
nonisolated extension Item: Codable {
    private nonisolated enum Key: String, CodingKey { case kind }

    func encode(to encoder: any Encoder) throws {
        let (kind, x) = parts
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(kind, forKey: .kind)
        try x.encode(to: encoder)
    }

    init(from decoder: any Decoder) throws {
        let kind = try decoder.container(keyedBy: Key.self).decode(String.self, forKey: .kind)
        self = switch kind {
        case "step": .step(try StepWaits(from: decoder))
        case "question": .question(try Question(from: decoder))
        case "permission": .permission(try Question(from: decoder))
        case "stopped": .stopped(try Rest(from: decoder))
        case "paused": .paused(try Rest(from: decoder))
        case "plan": .plan(try Rest(from: decoder))
        case "finished": .finished(try Rest(from: decoder))
        case "card": .card(try Card(from: decoder))
        case "post": .post(try Post(from: decoder))
        case "run": .run(try Run(from: decoder))
        case "project": .project(try Project(from: decoder))
        case "chat": .chat(try Chat(from: decoder))
        case "workflow": .workflow(try Flow(from: decoder))
        case "person": .person(try Said(from: decoder))
        case "agent": .agent(try Said(from: decoder))
        case "notice": .notice(try Said(from: decoder))
        case "work": .work(try Work(from: decoder))
        case "shown": .shown(try Shown(from: decoder))
        case "machine": .machine(try Machine(from: decoder))
        case "asked": .asked(try Asked(from: decoder))
        case "file": .file(try FileEntry(from: decoder))
        case "root": .root(try Root(from: decoder))
        default: throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: kind))
        }
    }
}
