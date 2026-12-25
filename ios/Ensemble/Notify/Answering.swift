import Foundation
import UserNotifications

// What the person says to an agent on a notification, without opening the app (iphone-app.md, "Notifications").

/// The notification that something in the outbox was answered on, for what is said of it later
nonisolated struct Rang: Codable, Hashable, Sendable {
    var title: String
    /// As it came from the computer: a tap on the app's own one leads where that one did
    var sealed: String
    /// It goes only while this rings still, since no computer refuses it when it is too late
    var only: String?
}

/// What was pressed on a notification, and what stood there then
nonisolated struct Pressed: Hashable, Sendable {
    /// The notification's own id
    var id: String
    var press: Press
    var words = ""
    var title, body: String
    /// No computer of theirs writes one
    var subtitle = ""
    /// The pictures that stood there, by where they are from
    var pictures: [String] = []
    /// What the choices were called
    var opened: OpenedNotice?
    var sealed: String?
}

nonisolated extension Pressed {
    /// Nothing when it was the notification itself that was tapped
    init?(_ response: UNNotificationResponse) {
        guard let press = Press(id: response.actionIdentifier) else { return nil }
        let asked = response.notification.request, its = asked.content
        self.init(id: asked.identifier, press: press, words: (response as? UNTextInputNotificationResponse)?.userText ?? "", title: its.title, body: its.body,
                  subtitle: its.subtitle, pictures: its.attachments.map(\.identifier), opened: OpenedNotice(its.userInfo), sealed: its.userInfo["sealed"] as? String)
    }
}

nonisolated extension Buttons {
    /// Whether this is one of them. Which choices a question has stands in the notification.
    func has(_ press: Press) -> Bool {
        switch press {
        case .choose(let ids):
            switch self {
            case .allow: ids == [Press.accept] || ids == [Press.decline]
            case .decline: ids == [Press.decline]
            case .choices, .choicesOnly: !ids.isEmpty
            default: false
            }
        case .approve: self == .approve || self == .approveOnly
        case .words: [.choices, .answer, .approve, .change].contains(self)
        case .fix: self == .fix
        case .takeBack: self == .kept
        case .tick: false
        }
    }
}

extension Pressed {
    /// Puts it on the disk, as what the app itself sends for the same. Nothing when it can't be an answer to what the computer has sealed for this phone, or when
    /// something else stood there: nobody who can send through Apple gets anything approved, and nobody approves what they haven't seen.
    @MainActor func put(in phone: Phone) -> Entry? {
        guard let sealed, let its = Notice(sealed, Notify.notices?.keys), let answer = its.answer, let from = its.notification.data,
              (its.notification.title, its.notification.body) == (title, body), subtitle.isEmpty,
              let buttons = its.buttons(pictured: answer.picture.map { pictures.contains($0.from) } ?? false), buttons.has(press), its.opened(buttons) == opened else { return nil }
        let chat = JSON.string(Far.far(from.computer, answer.chat)), item = Far.far(from.computer, answer.item), version = JSON.string(answer.version ?? "")
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        var rang = Rang(title: title, sealed: sealed)
        var with: JSON = ["chat": chat]
        switch press {
        case .takeBack, .tick: return nil
        case .approve:
            (with["step"], with["version"]) = (.string(answer.item), version)
            return phone.outbox.put("step.approve", with, about: W.earlierDraft, rang: rang)
        case .fix:
            (with["words"], with["pressed"]) = (.string(W.stoppedSays), true)
            rang.only = from.rings?.first
            return phone.outbox.put("chat.send", with, rang: rang)
        case .words where words.isEmpty: return nil
        case .words where answer.kind != .question:
            (with["step"], with["version"], with["notes"]) = (.string(answer.item), version, [["words": .string(words)]])
            // Should the draft have been replaced it comes back to the step, like any other note
            return phone.outbox.put("step.send", with, about: W.earlierDraft, list: [Note(id: UUID().uuidString.lowercased(), words: words, of: answer.version)], rang: rang)
        case .words:
            with["words"] = .string(words)
        case .choose(let ids):
            let choices = (answer.choices ?? []).filter { ids.contains($0.id) }
            guard choices.count == ids.count, ids.count == 1 || answer.several == true else { return nil }
            if answer.several == true { with["answers"] = .object([item: .list(ids.map(JSON.string))]) } else { with["choice"] = .string(ids[0]) }
        }
        with["request"] = .string(item)
        phone.keep[typed: "answer:\(item)"] = nil // what was half given in the app
        return phone.outbox.put("chat.answer", with, said: words.isEmpty ? answer.said(press) : words, rang: rang)
    }
}

nonisolated private extension Notice.Answer {
    /// The choices that were pressed, as they are read
    func said(_ press: Press) -> String {
        guard case .choose(let ids) = press else { return "" }
        return (choices ?? []).filter { ids.contains($0.id) }.map(\.words).joined(separator: ", ")
    }
}

extension Notify {
    /// From the press on, the connection too. iOS gives half a minute, and what is on its way by then has ten more seconds (`Phone.sleep`). A trial has less
    static var answersIn = Duration.seconds(15)

    /// The person has pressed something on a notification, and the app may have been started for nothing else. It is on the disk first. Comes back when the
    /// computer has said what came of it, or when nobody can wait for that any longer: then the phone says so, and it goes later by itself.
    func answer(_ its: Pressed) async {
        guard let phone, let notices = Self.notices else { return }
        phone.readAgain()
        if its.press == .takeBack { return takesBack(its.id) }
        guard let entry = its.put(in: phone) else { return notices.say(OwnNotice(id: its.id, title: its.title, words: W.notAnswered, sealed: its.sealed), after: nil) }
        // Said all the same should iOS end the app before that
        say(kept: entry, after: 30)
        let until = ContinuousClock.now + Self.answersIn, c = phone.outbox.whose(entry)
        await phone.briefly(within: Self.answersIn) {
            while waits(entry.id) != nil, !c.off, !phone.isOffline, phone.account.barred == nil, .now < until { try? await Task.sleep(for: .milliseconds(100)) }
        }
        guard let still = waits(entry.id) else { return }
        // This phone may have been removed since. The app says that, and has what was written
        if phone.account.barred == nil, !phone.outbox.left(still) { say(kept: still) } else { say(still, W.notAnswered) }
    }

    private func waits(_ id: String) -> Entry? { phone?.outbox.every.first { $0.id == id && $0.error == nil } }

    private func takesBack(_ id: String) {
        guard let phone, let entry = waits(id) else { return }
        // On its way by now
        if entry.went == true { return say(kept: entry) }
        if entry.list != nil { phone.notes.takeBack(entry) }
        phone.outbox.drop(id)
    }

    private func say(_ e: Entry, _ words: String, kept: Bool = false, after: Double? = nil) {
        guard let rang = e.rang else { return }
        Self.notices?.say(OwnNotice(id: e.id, title: rang.title, words: words, sealed: rang.sealed, isKept: kept), after: after)
    }

    private func say(kept e: Entry, after: Double? = nil) {
        guard let phone else { return }
        let name = phone.isOffline ? nil : phone.outbox.whose(e).called, said = e.said ?? ""
        let words = switch e.what {
        case "step.approve": W.approvalKept(name)
        case "step.send": W.noteKept(name)
        case "chat.send": W.answerKept(W.fix, name)
        default: W.answerKept(said.count > 60 ? "\(said.prefix(60))…" : said, name)
        }
        say(e, words, kept: e.went != true && after == nil, after: after)
    }

    /// The computer didn't take what was answered on a notification. What the person wrote is in the app still.
    func refused(_ e: Entry, _ why: Refused) {
        guard let name = phone?.outbox.whose(e).called else { return }
        switch (why.code, e.what) {
        case ("stale", "step.approve"): say(e, W.approvalStale(name))
        case ("stale", _): say(e, W.noteStale)
        case ("not_allowed", _): say(e, W.onlyLook)
        case ("gone", _): say(e, why.words.isEmpty ? W.noticeOver : why.words)
        default: say(e, why.words.isEmpty ? "\(W.notTaken(name))." : "\(W.notTaken(name)). \(why.words)")
        }
    }
}
