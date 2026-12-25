import Foundation

/// A screen's address, one for each of the page's (phone/main.js, `ROUTES`), and the account's. `text` is the page's own form of it, which notifications carry:
/// "#/chat/…/step/…". Ids are the computer's and may hold any sign.
nonisolated enum Way: Hashable, Sendable {
    case inbox, chats, projects, workflows
    case project(String, files: String? = nil)
    case workflow(String)
    case run(String)
    case new(project: String? = nil)
    case chat(String)
    case step(chat: String, step: String)
    case review(String)
    case computer, account, join
}

nonisolated extension Way {
    init?(_ text: String) {
        guard let hash = text.firstIndex(of: "#") else { return nil }
        let after = text[text.index(after: hash)...]
        let raw = after.dropFirst().split(separator: "/", omittingEmptySubsequences: false), parts = raw.compactMap { String($0).removingPercentEncoding }
        guard after.isEmpty || after.first == "/", parts.count == raw.count, !parts.dropFirst().prefix(2).contains("") else { return nil }
        switch (parts[0], parts.count) {
        case ("", 1): self = .inbox
        case ("chats", 1): self = .chats
        case ("projects", 1): self = .projects
        case ("project", 2): self = .project(parts[1])
        case ("project", 4...) where parts[2] == "files" && parts[3...] != [""]: self = .project(parts[1], files: parts[3...].joined(separator: "/"))
        case ("workflows", 1): self = .workflows
        case ("workflow", 2): self = .workflow(parts[1])
        case ("run", 2): self = .run(parts[1])
        case ("chat", 2): self = .chat(parts[1])
        case ("chat", 4) where parts[2] == "step" && !parts[3].isEmpty: self = .step(chat: parts[1], step: parts[3])
        case ("new", 1): self = .new()
        case ("new", 2): self = .new(project: parts[1])
        case ("review", 2): self = .review(parts[1])
        case ("join", 1): self = .join
        case ("computer", 1): self = .computer
        case ("account", 1): self = .account
        default: return nil
        }
    }

    var text: String {
        switch self {
        case .inbox: "#/"
        case .chats: Self.join("chats")
        case .projects: Self.join("projects")
        case .project(let id, nil): Self.join("project", id)
        case .project(let id, let files?): Self.join("project", id, "files", files)
        case .workflows: Self.join("workflows")
        case .workflow(let id): Self.join("workflow", id)
        case .run(let id): Self.join("run", id)
        case .new(nil): Self.join("new")
        case .new(let project?): Self.join("new", project)
        case .chat(let id): Self.join("chat", id)
        case .step(let chat, let step): Self.join("chat", chat, "step", step)
        case .review(let id): Self.join("review", id)
        case .join: Self.join("join")
        case .computer: Self.join("computer")
        case .account: Self.join("account")
        }
    }

    // As the page's `encodeURIComponent`
    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
    private static func join(_ parts: String...) -> String {
        "#/" + parts.map { $0.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }.joined(separator: "/")
    }
}

nonisolated extension Way: Codable {
    init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let way = Way(text) else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "no such address")) }
        self = way
    }
    func encode(to encoder: any Encoder) throws {
        var one = encoder.singleValueContainer()
        try one.encode(text)
    }
}

/// The three places at the bottom
nonisolated enum Place: String, CaseIterable, Hashable, Sendable {
    case inbox, chats, projects
}
