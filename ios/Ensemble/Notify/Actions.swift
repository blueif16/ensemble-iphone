import UserNotifications

// What iOS puts on a notification for each of the Buttons: the app tells it at each start, and NoticeAnswers/ puts a question's own choices there.

nonisolated extension Buttons {
    var category: UNNotificationCategory { UNNotificationCategory(identifier: rawValue, actions: actions(), intentIdentifiers: [], hiddenPreviewsBodyPlaceholder: hidden) }

    /// What lets the agent go on stands last, next to the thumb, and a double tap on the watch takes the first one. `choices`: a question's, each with its id and
    /// its words. `ticked`: those that are marked by now, where more than one may be taken; none where each of them is the answer. `seen`: all that is asked is before
    /// the person. Only our own page knows that. A Watch and a Mac that show the phone's notifications have the category's buttons, over a text that they cut as they
    /// like, so no category has Allow.
    func actions(_ choices: [[String]] = [], ticked: [String]? = nil, seen: Bool = false) -> [UNNotificationAction] {
        let own: [UNNotificationAction] = switch self {
        case .allow: seen ? [no, Self.button(.choose([Press.accept]), W.allow, "check")] : [no]
        case .decline: [no]
        // A category that has only a field: iOS opens it at once, with its keyboard, and the choices that our page puts there would lie under it, out of VoiceOver's reach
        case .choices where choices.isEmpty: []
        case .choices, .answer: [Self.field(W.ownAnswer, W.ownAnswer)]
        case .choicesOnly, .look: []
        case .approve: [note, yes]
        case .approveOnly: [yes]
        case .change: [note]
        case .fix: [Self.button(.fix, W.fix, "right")]
        case .kept: [Self.button(.takeBack, W.takeBack, "undo")]
        }
        // With no room for it the question is answered in one's own words in the app, a tap away
        let room = choices.count < Self.most ? own : []
        guard let ticked else { return choices.map { Self.button(.choose([$0[0]]), $0[1], nil) } + room }
        let rows = choices.map { Self.button(.tick($0[0]), $0[1], ticked.contains($0[0]) ? "check" : nil, []) }, these = choices.filter { ticked.contains($0[0]) }
        return rows + (these.isEmpty ? room : [Self.button(.choose(these.map { $0[0] }), W.sendsThese(these.map { $0[1] }.joined(separator: ", ")), "up")])
    }

    // Nothing goes on by it, so it can be said to an agent without the phone being unlocked
    private var no: UNNotificationAction { Self.button(.choose([Press.decline]), W.dontAllow, "close", []) }
    private var yes: UNNotificationAction { Self.button(.approve, W.approve, "check") }
    private var note: UNNotificationAction { Self.field(W.writeNote, W.noteWhole) }

    // With `.authenticationRequired` iOS asks whose phone it is before the app hears of it. The icons are the app's own, in Resources/Buttons.xcassets
    private static func button(_ press: Press, _ words: String, _ picture: String?, _ asks: UNNotificationActionOptions = .authenticationRequired) -> UNNotificationAction {
        UNNotificationAction(identifier: press.id, title: words, options: asks, icon: picture.map { UNNotificationActionIcon(templateImageName: $0) })
    }
    private static func field(_ words: String, _ inIt: String) -> UNNotificationAction {
        UNTextInputNotificationAction(identifier: Press.words.id, title: words, options: .authenticationRequired, icon: UNNotificationActionIcon(templateImageName: "pen"),
                                      textInputButtonTitle: W.send, textInputPlaceholder: inIt)
    }

    /// What stands there while the phone hides what notifications say
    private var hidden: String {
        switch self {
        case .allow, .decline: W.permission
        case .choices, .choicesOnly, .answer: W.question
        case .approve, .approveOnly, .change: W.ready("Something")
        case .fix: W.agentStopped
        case .look: W.waits(1)
        case .kept: W.answerWaits
        }
    }
}
