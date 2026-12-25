import Foundation

/// The answer to a review an agent waits on (`ensemble review`), the first one from anywhere counts: the feedback document of the app's own reader with its Markdown and exit code (agent-api `Reviewed`), with
/// the person's words as one comment on the whole file.
nonisolated enum Reviewed {
    static func name(_ path: String) -> String { path.split { $0 == "/" || $0 == "\\" }.last.map(String.init) ?? path }

    /// The same as a person says it: "Storyboard" for "boards/STORYBOARD.md", "Bee dance 2" for "bee-dance_2.mp4". An address stays as it is
    static func called(_ path: String) -> String {
        let name = name(path)
        if Review.isWeb(path) { return name }
        let bare = name.firstMatch(of: /(.+)\.[A-Za-z][A-Za-z0-9]{0,4}$/).map { String($0.1) } ?? name
        // What joins words is a space, and what joins numbers stays: a date
        var words = bare.replacing(/([^0-9])[-_]+|[-_]+([^0-9])/) { "\($0.1 ?? "") \($0.2 ?? "")" }.trimmingCharacters(in: .whitespaces)
        // A name all in capitals is one that is only written so. Four of them may be one: SPEC, TODO, HTML
        if words.count > 4, words == words.uppercased() { words = words.lowercased() }
        return words.isEmpty ? name : words.prefix(1).uppercased() + words.dropFirst()
    }

    /// The person's notes as those words, each with what it is about: the beginning of the passage, the second, the picture, and the spot in it
    @MainActor static func words(_ notes: [Note]) -> String {
        notes.map { x in
            let spot = StepDesk.spot(x.place).map { " at \($0.x) %, \($0.y) %" } ?? ""
            let about = x.quote.flatMap(Step.some).map { "“\($0)”" } ?? (x.at.map { W.clock($0) } ?? StepDesk.path(x.place).map(name)).map { $0 + spot }
            return about.map { "\($0): \(x.words)" } ?? x.words
        }
        .joined(separator: "\n")
    }

    /// `version`: the SHA-256 of the file that the person saw, where they were shown the file itself
    static func answer(_ review: Review, approved: Bool, words: String, version: String? = nil, now: Double = milliseconds()) -> JSON {
        let line = words.replacingOccurrences(of: "\n", with: " ")
        let anchor: JSON = ["status": "document", "lines": .null, "quote": "", "heading_path": .list([])]
        let comment: JSON = ["id": "c1", "body": .string(words), "state": "open", "new": true, "anchor": anchor, "addressed": .null]
        var feedback: JSON = [
            "kind": "review", "review_id": .null, "file": .string(review.path), "verdict": approved ? "approved" : "changes_requested", "why": .string(review.why), "version": version.map(JSON.string) ?? .null, "baseline": .null,
            "changed_blocks": 0, "removed_blocks": 0, "comments": .list(words.isEmpty ? [] : [comment]), "at_ms": .number(now.rounded(.down)),
        ]
        var markdown = "# Review of \(name(review.path)): \(approved ? "approved" : "changes requested")\n\n- File: \(review.path)\n\(version.map { "- Version: \($0)\n" } ?? "")- Changed blocks: 0, removed: 0\n"
        if !words.isEmpty { markdown += "\n## Comments\n\n- **c1** (whole document, new): \(line)\n" }
        // Web pages to choose from (agent-api `pages::Answer`). They don't stand here side by side, so the phone answers in words only.
        if review.pages.count > 1 {
            markdown = "# Review of \(review.pages.count) pages: none chosen\n\n- Asked: \(review.why)\n- Pages: \(review.pages.joined(separator: ", "))\n- They said: \(line)\n"
            (feedback["comments"], feedback["pages"], feedback["chosen"], feedback["words"], feedback["version"]) = (.list([]), .list(review.pages.map(JSON.string)), .null, .string(words), .null)
        }
        return ["Ok": ["feedback": feedback, "markdown": .string(markdown), "exit_code": .number(approved && review.pages.count < 2 ? 0 : 1)]]
    }
}

nonisolated extension Review {
    /// The whole of it as a step that waits, so that it has the page of one. In front is its film, its text, or its pictures
    func step(_ id: String) -> Step {
        let front = front, film = Kinds.isFilm(front.first)
        return Step(
            id: id, label: Reviewed.called(path), status: .waiting, ask: "approve", view: Self.isText(front.first ?? "") ? "document" : nil, show: front.first, pictures: Kinds.isPicture(front.first) ? front : [],
            rounds: [Round(show: front.first, look: why, picture: film ? front.first.map { "\($0)#t=0" } : nil)])
    }
    /// What there is besides, in the order in which it was named
    var besides: [String] {
        let front = Set(front)
        return all.filter { !front.contains($0) }
    }
    /// Whether this phone can show it at all. Files come through the chat they belong to
    func shows(_ path: String) -> Bool { Self.isWeb(path) || hasFiles && (Kinds.isFilm(path) || Self.isText(path) || Kinds.isPicture(path)) }

    private var hasFiles: Bool { thread_id?.isEmpty == false }
    private var all: [String] { ([path] + images + pages).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }
    /// Its file, with the other pictures when it is one
    private var front: [String] {
        guard hasFiles else { return [] }
        if !Self.isWeb(path), Kinds.isFilm(path) || Self.isText(path) { return [path] }
        return all.filter { !Self.isWeb($0) && Kinds.isPicture($0) }
    }
    static func isWeb(_ path: String) -> Bool { path.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil }
    private static func isText(_ path: String) -> Bool { path.range(of: #"\.(md|markdown|txt)$"#, options: [.regularExpression, .caseInsensitive]) != nil }
}
