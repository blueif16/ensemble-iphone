import SwiftUI

/// The conversation: what was said, and what this phone has to say and the computer doesn't know yet. It is made anew only when a line comes or goes;
/// text that grows is its row's own matter.
struct TalkList: View {
    let topic: ChatTopic
    let texts: Texts
    let draft: Draft
    @Environment(Phone.self) private var phone

    var body: some View {
        let its = phone.whose(topic.id), all = phone.outbox.of(topic.id), answered = phone.outbox.answered(in: topic.id)
        // When its computer isn't one of the person's any more, what they wrote for it is all that there is
        let said: [Line] = !its.listed ? [] : answered.isEmpty ? topic.items : topic.items.filter { !answered.contains($0.id) }
        let out = its.listed ? all.filter { stands($0, its.live) } : all
        LazyVStack(alignment: .leading, spacing: 20) {
            let beside = its.live || !its.listed ? [] : topic.beside
            if said.isEmpty { Bare(topic: topic, waits: !out.isEmpty || !beside.isEmpty) }
            ForEach(said) { TalkRow(line: $0, chat: topic.id, texts: texts, draft: draft) }
            if !said.isEmpty, let error = topic.error { NoticeRow(words: error.says) } else if let note = topic.note { NoticeRow(words: note.words(its)) }
            ForEach(beside) { ShownThing(shown: $0, chat: topic.id) }
            if !out.isEmpty { Outgoing(topic: topic, entries: out, draft: draft) }
        }
    }

    /// Notes and an approval stand at their step, a Stop and the answer to a review only while they wait
    private func stands(_ e: Entry, _ live: Bool) -> Bool {
        e.error != nil || e.what == "chat.send" || e.what == "chat.answer" || (!live && (e.what == "chat.stop" || e.what == "window.answer"))
    }
}

/// A chat in which nothing stands: it isn't there any more, or nothing has been said yet
private struct Bare: View {
    let topic: ChatTopic
    let waits: Bool

    var body: some View {
        if let error = topic.error { Heading(error.says) } else if topic.chat != nil, topic.note == nil, !waits { Text(W.emptyChat).type(.body).foregroundStyle(.ink2) }
    }
}

/// What waits to go out. It has to read every message to know which of them have arrived, so it is a view of its own, and there only while something waits.
private struct Outgoing: View {
    let topic: ChatTopic
    let entries: [Entry]
    let draft: Draft
    @Environment(Phone.self) private var phone

    var body: some View {
        let there = entries.contains { $0.what == "chat.send" && $0.error == nil } ? phone.outbox.arrived(in: topic) : []
        ForEach(entries.filter { !there.contains($0.id) }) { OutRow(entry: $0, draft: draft) }
    }
}

private extension Refused {
    var says: String { words.isEmpty ? W.goneChat : words }
}
extension ChatTopic.Note {
    @MainActor func words(_ its: Computer) -> String {
        switch self {
        case .coming: W.chatStillComing
        case .damaged: W.copyDamaged
        case .absent: W.chatOnlyOn(its.name, its.since.map(W.hour))
        }
    }
}
