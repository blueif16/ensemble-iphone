import Foundation

/// What can be pressed on a notification, as the category that iOS knows it by. The extension that opens the notification picks one (Notice.swift), and the
/// app has told iOS what each has (Actions.swift).
nonisolated enum Buttons: String, CaseIterable {
    // An agent asks whether it may do something. With `allow` all of it is in the text, and Allow is there as soon as the opened page shows all of it (NoticeAnswers/)
    case allow, decline
    // An agent asks: its choices with or without words of one's own, or only these. The choices are put there by NoticeAnswers/
    case choices, choicesOnly = "choices only", answer
    // A draft waits: a picture that stands there, with or without words, and anything else with words alone
    case approve, approveOnly = "approve only", change
    // An agent broke off
    case fix
    // Nothing: this phone may only look, or it is answered in the app alone
    case look
    // One of the app's own: an answer that hasn't gone yet
    case kept

    /// How many iOS sets on one (Apple's Human Interface Guidelines, Notifications)
    static let most = 4
}

/// What was pressed, as the id of its button
nonisolated enum Press: Hashable {
    /// Of a question's choices, or of a permission's two
    case choose([String])
    case approve, fix
    /// What the person has typed there
    case words
    case takeBack
    /// One of a question's choices, where more than one may be taken: it is only marked, and what is marked goes together
    case tick(String)

    static let accept = "accept", decline = "decline"
    private static let chose = "choose ", ticks = "tick "

    var id: String {
        switch self {
        // The ids are the computer's and may be anything
        case .choose(let ids): Self.chose + ((try? JSONEncoder().encode(ids)) ?? Data()).b64
        case .approve: "approve"
        case .fix: "fix"
        case .words: "words"
        case .takeBack: "take back"
        case .tick(let id): Self.ticks + Data(id.utf8).b64
        }
    }

    init?(id: String) {
        if id.hasPrefix(Self.chose) {
            guard let list = Data(b64: String(id.dropFirst(Self.chose.count))), let ids = try? JSONDecoder().decode([String].self, from: list) else { return nil }
            self = .choose(ids)
        } else if id.hasPrefix(Self.ticks) {
            guard let its = Data(b64: String(id.dropFirst(Self.ticks.count))), let id = String(data: its, encoding: .utf8) else { return nil }
            self = .tick(id)
        } else {
            guard let its = [Press.approve, .fix, .words, .takeBack].first(where: { $0.id == id }) else { return nil }
            self = its
        }
    }
}
