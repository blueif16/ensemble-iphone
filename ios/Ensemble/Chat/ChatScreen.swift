import SwiftUI

/// One chat: what was said, its questions, and at the foot what stands now and the box to write in
struct ChatScreen: View {
    let id: String
    @Environment(Phone.self) private var phone
    @State private var draft = Draft()
    @State private var texts = Texts()
    @State private var to = ScrollPosition(edge: .bottom)
    @State private var atEnd = true
    @State private var byHand = false
    @State private var moved = ContinuousClock.now
    @State private var follows = false
    /// Somebody has set out from the end without a finger
    @State private var leaves = false
    /// How high a picture may be
    @State private var highest: CGFloat = 510
    @Environment(\.accessibilityReduceMotion) private var still

    /// How far down the page can go, how high its frame is, and how it stands to its end
    private struct Reach: Equatable {
        enum Its { case at, near, far }
        let end: CGFloat, frame: CGFloat, its: Its
        init(_ of: ScrollGeometry) {
            (end, frame) = (of.contentSize.height + of.contentInsets.bottom, of.containerSize.height)
            let under = end - of.visibleRect.maxY
            its = under < 1 ? .at : under < 90 ? .near : .far
        }
    }

    var body: some View {
        let topic = phone.chat(id)
        ScrollView {
            // The foot has 8 over it by itself
            TalkList(topic: topic, texts: texts, draft: draft)
                .padding(.horizontal, Space.edge).padding(.top, 20).padding(.bottom, 12).frame(maxWidth: Size.column).frame(maxWidth: .infinity)
        }
        // Opens at the newest and stays with it while text grows; who has scrolled away stays where they are
        .defaultScrollAnchor(.bottom, for: .initialOffset).defaultScrollAnchor(.bottom, for: .sizeChanges).defaultScrollAnchor(.top, for: .alignment)
        .scrollPosition($to).scrolledByHand()
        .onScrollGeometryChange(for: Reach.self) { Reach($0) } action: { was, now in
            // `.sizeChanges` lets go of the end when a page grows that was higher than the screen already, and knows nothing of a foot that gets higher. While
            // rows are measured and while the keyboard comes, the page also jumps away by itself: with what has changed or right after it, and at once. All else
            // is somebody who scrolls, and not all of them have a hand in it: a tap on the clock, VoiceOver, a keyboard. They leave the end by a little first, which the
            // page never does by itself, and then come rows that weren't measured, which change the end once more
            let changes = (now.end, now.frame) != (was.end, was.frame)
            if changes { moved = .now }
            let itself = changes && !leaves || was.its == .at && now.its == .far && moved.duration(to: .now) < .seconds(0.3)
            if now.its != .near { leaves = false } else if was.its == .at, !changes, !byHand { leaves = true }
            if atEnd, !byHand, itself { follow() } else { atEnd = now.its != .far }
        }
        .onScrollPhaseChange { byHand = $1.byHand }
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .bottomTrailing) {
            if !atEnd {
                RoundButton(.down, W.toEnd, act: toEnd).floats(in: .circle, answers: true).padding(.trailing, Space.float).padding(.bottom, 4)
                    .transition(still ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .animation(.ease, value: atEnd)
        .foot(away: false) { ChatFoot(topic: topic, draft: draft, send: send) { tell($0, pressed: true) } }
        .background(.paper)
        .background { Color.clear.ignoresSafeArea(.keyboard).onGeometryChange(for: CGFloat.self) { ($0.size.height * 0.6).rounded() } action: { highest = $0 } }
        .environment(\.highest, highest)
        .modifier(ChatBar(topic: topic))
        .leaves()
        // The pill says what the Inbox knows of this chat: a post that goes out, a plan to read
        .watching(chat: id).watching(.inbox)
        .unseen(unless: topic.chat != nil || topic.error != nil || topic.note != nil, of: phone.whose(id))
        .task(id: topic.items.isEmpty) { await texts.prepare(topic.items.reversed().compactMap { if case .agent(let x) = $0.item { (x.id, x.text) } else { nil } }) }
        .sensoryFeedback(.impact(weight: .light), trigger: draft.sent)
    }

    /// Stays with the end, and looks once more right after. Not each time that the end moves: the rows that are measured there move it again, and within one update that may
    /// never come to rest
    private func follow() {
        if follows { return }
        follows = true
        to.scrollTo(edge: .bottom)
        Task {
            follows = false
            if atEnd, !byHand, !leaves { to.scrollTo(edge: .bottom) }
        }
    }

    private func toEnd() { withAnimation(still ? nil : .settle) { to.scrollTo(edge: .bottom) } }

    /// The answer to `asked`, else a message; with nothing written and nothing added, Stop. The page may be gone by then, and its box doesn't tell the phone any more
    private func send(_ asked: Question?) {
        let said = draft.said, topic = phone.chat(id), hasFiles = !phone.parcels.of("with:\(id)").isEmpty
        if said.isEmpty, !hasFiles { return stop(topic) }
        (draft.words, draft.begun) = ("", nil)
        for key in ["draft:\(id)", "begun:\(id)"] { phone.keep[typed: key] = nil }
        if !hasFiles, let asked {
            phone.answer(asked, [asked.id: Given(words: said)], in: id)
            draft.sent += 1
        } else { tell(said, pressed: false) }
        toEnd()
    }

    /// `pressed`: the words are a button's, not the person's own
    private func tell(_ said: String, pressed: Bool) {
        let topic = phone.chat(id)
        let last = topic.items.reversed().lazy.compactMap { if case .person(let s) = $0.item { s.id } else { nil } }.first
        let files = pressed ? [] : phone.parcels.take("with:\(id)", for: phone.whose(id))
        phone.outbox.put("chat.send", ["chat": .string(id), "words": .string(said), "pressed": pressed ? true : nil], after: topic.chat == nil ? nil : last ?? "", files: files)
        draft.sent += 1
    }

    private func stop(_ topic: ChatTopic) {
        guard topic.chat?.state == .working, !phone.outbox.stops(id) else { return }
        phone.outbox.put("chat.stop", ["chat": .string(id)], said: W.stop)
        draft.sent += 1
    }
}
