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
    /// How high a picture may be
    @State private var highest: CGFloat = 510
    @Environment(\.accessibilityReduceMotion) private var still

    /// How far down the page can go, and whether its end is seen
    private struct Reach: Equatable { let end: CGFloat, isEnd: Bool, y: CGFloat, all: String }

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
        .onScrollGeometryChange(for: Reach.self) { Reach(end: $0.contentSize.height + $0.contentInsets.bottom, isEnd: $0.contentSize.height + $0.contentInsets.bottom - $0.visibleRect.maxY < 90, y: $0.contentOffset.y, all: "\($0.contentSize.height) in \($0.containerSize.height), \($0.contentInsets.top) \($0.contentInsets.bottom)") } action: { was, now in
            // `.sizeChanges` lets go of the end when a page grows that was higher than the screen already, and knows nothing of a foot that gets higher. While
            // rows are measured the end moves several times before the page has followed it once, and the page jumps back by itself. So only who scrolls leaves it
            looksAt("\(id) \(was.end) \(was.isEnd) \(was.y) -> \(now.end) \(now.isEnd) \(now.y) (\(now.all)) atEnd \(atEnd) hand \(byHand) person \(to.isPositionedByUser)")
            if was.end == now.end, was.isEnd == now.isEnd { return }
            let scrolls = byHand || now.end == was.end && to.isPositionedByUser
            if atEnd, !scrolls, now.end != was.end || !now.isEnd { to.scrollTo(edge: .bottom) } else { atEnd = now.isEnd }
        }
        .onScrollPhaseChange { byHand = $1.byHand; looksAt("phase \($1)") }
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

#if DEBUG
import Foundation
private var looked = ""
func looksAt(_ words: String) {
    guard let file = ProcessInfo.processInfo.environment["SAMPLE"] else { return }
    looked += "\(Date.now.timeIntervalSince1970) \(words)\n"
    try? looked.write(toFile: "\(file)-chat-\(ProcessInfo.processInfo.processIdentifier).txt", atomically: true, encoding: .utf8)
}
#else
func looksAt(_ words: String) {}
#endif
