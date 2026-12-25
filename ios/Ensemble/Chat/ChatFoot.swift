import SwiftUI

/// What the person is writing in one chat. It is kept on the phone with every letter.
@Observable final class Draft {
    var words = ""
    /// What the first letter was written as, and all of it stays that. Nothing before it
    var begun: Begun?
    enum Begun: Equatable { case message, answer(_ question: String) }
    /// Counts what goes out, for the touch that answers it
    var sent = 0
    var said: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// What was taken back stands before what was written since
    func again(_ its: String, as begun: Begun = .message) {
        self.begun = begun
        words = [its, words].filter { !$0.isEmpty }.joined(separator: "\n")
    }
    /// What was written on the card of a question in this chat that has its answer by now, from here or from anywhere else, goes on in the box
    func gathers(_ topic: ChatTopic, _ phone: Phone) {
        for key in phone.keep.typed.keys("answer:") {
            let id = String(key.dropFirst(7))
            guard case .question(let q)? = topic.items.first(where: { $0.id == id })?.item, !q.isOpen, let had = phone.keep[typed: key]?.decoded(as: [String: Given].self) else { continue }
            phone.keep[typed: key] = nil
            let said = q.all.compactMap { had[$0.id]?.said }.filter { !$0.isEmpty }.joined(separator: "\n")
            if !said.isEmpty { again(said, as: .answer(id)) }
        }
    }
}

/// What stays at the foot of a chat: what stands now, and under it the box to write in. While the person writes the pill makes room.
struct ChatFoot: View {
    let topic: ChatTopic
    let draft: Draft
    /// With the question that it answered when it was pressed: another one may come before the last words are in that were said
    let send: (Question?) -> Void
    let tell: (String) -> Void
    @Environment(Phone.self) private var phone
    @Environment(\.accessibilityReduceMotion) private var still
    @FocusState private var writes: Bool
    @State private var saying = Saying()

    var body: some View {
        if phone.whose(topic.id).listed, topic.error?.code != "gone" {
            let says = phone.account.may && saying.says(hold: W.holdHere) != nil
            VStack(spacing: 0) {
                if says {
                    SayLine(saying: saying, hold: W.holdHere)
                        .overlay(alignment: .leading) { if saying.stays { SayCancel(saying: saying).padding(.leading, Space.edge) } }.transition(.opacity)
                }
                if !writes, saying.tip == nil { ChatPill(topic: topic, tell: tell) }
                if phone.account.may {
                    MessageBox(topic: topic, draft: draft, saying: saying, writes: $writes) {
                        send($0)
                        writes = false
                    }
                    .asWideAsText()
                } else { OnlyLook() }
            }
            .animation(still ? .ease : .settle, value: writes).animation(.ease, value: says)
            // The keyboard goes once no finger is on the button, which would move away under it
            .onChange(of: saying.stays) { if saying.stays { writes = false } }
            .speaks(saying, hold: W.holdHere) { writes = true }
        }
    }
}

/// Where the person writes, with the button that sends. With nothing written it stops the agent, while that works, and one can speak instead.
private struct MessageBox: View {
    let topic: ChatTopic
    @Bindable var draft: Draft
    let saying: Saying
    var writes: FocusState<Bool>.Binding
    let send: (Question?) -> Void
    @Environment(Phone.self) private var phone

    var body: some View {
        let with = "with:\(topic.id)", its = phone.whose(topic.id), hasFiles = !phone.parcels.of(with).isEmpty, adds = !phone.parcels.isOff
        let isEmpty = draft.said.isEmpty && !hasFiles, hears = saying.now != nil, works = topic.chat?.state == .working, stops = isEmpty && !hears && works, key = "draft:\(topic.id)"
        let speaks = saying.can && (draft.said.isEmpty || hears), nothing = draft.said.isEmpty && !hears
        // With files it is a message, and not the answer to what was asked
        let to = hasFiles ? nil : phone.answered(by: draft, in: topic), strays = isEmpty && !hears || to != nil ? nil : asMessage
        VStack(spacing: 0) {
            // Until the chat is there nobody knows what is open in it
            if let strays, topic.chat != nil {
                Text(strays).type(.small).foregroundStyle(.ink2).dynamicTypeSize(...DynamicTypeSize.accessibility1) // the words keep their room over the keyboard
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, adds ? 16 : 0).padding(.trailing, 16).padding(.top, 10).padding(.bottom, 2).transition(.opacity)
            }
            if hasFiles { ChosenFiles(draft: with, computer: its).padding(.top, 4).padding(.bottom, 6).clipShape(.rect(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous)) }
            HStack(alignment: .bottom, spacing: adds ? 4 : 8) {
                if adds { AddFiles(draft: with, computer: its).givesWay(to: saying) }
                MessageField(to == nil ? W.message : W.ownAnswer, text: $draft.words).focused(writes).frame(minHeight: Size.touch)
                if speaks { SayButton(saying, .box).transition(.opacity) }
                // While they speak its room stays, so the microphone doesn't move away from the finger
                if stops || !speaks || hasFiles || (hears && works) {
                    Button { if stops { send(nil) } else { saying.then { send(to) } } } label: { FixedIcon(stops ? .stop : .up).contentTransition(.opacity) }
                        .buttonStyle(SendButton(quiet: isEmpty)).keyboardShortcut(.return, modifiers: .command)
                        .disabled(stops ? phone.outbox.stops(topic.id) : isEmpty || saying.holdsBack || phone.parcels.objects(with, for: its) != nil).accessibilityLabel(stops ? W.stop : W.send)
                        // Send becomes Stop under the finger. An answer whose question is gone goes out as a message once they could read that
                        .onceRead(stops ? W.stop : draft.begun == .message ? nil : strays)
                        .animation(.ease, value: stops).givesWay(to: saying).transition(.opacity)
                }
            }
        }
        .animation(.ease, value: speaks).animation(.ease, value: hasFiles).animation(.ease, value: strays)
        .composer(leading: adds ? 4 : 20)
        .onAppear {
            draft.words = phone.keep[typed: key]?.string ?? ""
            draft.begun = draft.words.isEmpty ? nil : phone.keep[typed: begun]?.string.map(Draft.Begun.answer) ?? .message
            draft.gathers(topic, phone)
            saying.writes { [draft] in draft.words } write: { [draft] in draft.words = $0 } keep: { [phone] in phone.keep[typed: key] = .string($0) }
            saying.keepsRunningAny()
        }
        .onChange(of: draft.words) { phone.keep[typed: key] = draft.words.isEmpty ? nil : .string(draft.words) }
        .onChange(of: nothing) {
            if nothing { draft.begun = nil } else if draft.begun == nil { draft.begun = phone.answers(in: topic).map { .answer($0.id) } ?? .message }
        }
        .onChange(of: draft.begun) { phone.keep[typed: begun] = if case .answer(let id)? = draft.begun { .string(id) } else { nil } }
        .onChange(of: topic.chat) { draft.gathers(topic, phone) }
        .onChange(of: strays) { if let strays { AccessibilityNotification.Announcement(strays).post() } }
    }

    /// Why it doesn't answer a question: the person wrote it as a message, or added files; or as the answer to another one, which isn't open any more
    private var asMessage: String? {
        if phone.answers(in: topic) != nil { return W.asMessage }
        if case .answer? = draft.begun { return W.questionOver }
        return nil
    }
    private var begun: String { "begun:\(topic.id)" }
}

extension Phone {
    /// The question that is answered with what is typed in the chat's box. Of several nobody could tell which, so each has a field of its own
    func answers(in chat: ChatTopic) -> Question? {
        guard !chat.isPermission, !chat.several, let q = chat.question, q.inBox, !outbox.answered(in: chat.id).contains(q.id) else { return nil }
        return q
    }
    /// The one that is answered with what stands there: the one it was begun for, for as long as that is open
    func answered(by draft: Draft, in chat: ChatTopic) -> Question? {
        switch draft.begun {
        case nil: answers(in: chat)
        case .message: nil
        case .answer(let id): outbox.answered(in: chat.id).contains(id) ? nil : chat.asks(id)
        }
    }
}

extension ChatTopic {
    /// This question, while it isn't answered on its computer
    func asks(_ id: String) -> Question? {
        guard case .question(let q)? = items.first(where: { $0.id == id })?.item, q.isOpen else { return nil }
        return q
    }
}

extension Outbox {
    /// Stop was pressed there, and the computer hasn't taken it yet
    func stops(_ chat: String) -> Bool { of(chat).contains { $0.what == "chat.stop" } }
    /// The questions there that have an answer here. One that the computer says is gone changes nothing
    func answered(in chat: String) -> Set<String> { Set(of(chat).filter { $0.what == "chat.answer" && $0.error?.code != "gone" }.compactMap { $0.with["request"]?.string }) }
}
