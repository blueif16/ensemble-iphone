import SwiftUI

/// What this phone has to say and the computer hasn't taken yet, as the person's own words, and under them how it stands: on its way, waiting for its
/// computer, or refused with the reason
struct OutRow: View {
    let entry: Entry
    let draft: Draft
    @Environment(Phone.self) private var phone

    var body: some View {
        let bad = phone.outbox.isBad(entry), says = Text(phone.outbox.says(entry)).type(.small).monospacedDigit().foregroundStyle(bad ? Color.fail : .ink3)
        VStack(alignment: .trailing, spacing: 8) {
            if let files = entry.files { SentFiles(ids: files) }
            if entry.files == nil || entry.with["words"]?.string?.isEmpty == false { ToTheRight { Bubble(words: entry.wrote) } }
            // The buttons stand beside the words, and under them when there isn't room for both
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.beside) { says.lineLimit(1); acts }
                VStack(alignment: .trailing, spacing: 0) {
                    says.multilineTextAlignment(.trailing)
                    HStack(spacing: Space.beside) { acts }
                }
            }
            .onceRead(entry.id + (bad ? " bad" : ""))
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder private var acts: some View {
        if phone.outbox.isBad(entry) {
            // What it was for isn't there any more: sending it again changes nothing
            if !phone.outbox.left(entry), entry.error?.code != "gone" { Button(W.tryAgain) { phone.outbox.again(entry.id) }.buttonStyle(LinkButton(small: true)) }
            // What was chosen isn't lost with it, nor an answer that came too late
            if entry.files != nil || entry.isAnswer && entry.error?.code == "gone" { Button(W.takeBack, action: takeBack).buttonStyle(LinkButton(small: true)) } else {
                Button(W.remove) { phone.outbox.drop(entry.id) }.buttonStyle(LinkButton(small: true))
            }
        } else if phone.outbox.isHere(entry) {
            Button(W.takeBack, action: takeBack).buttonStyle(LinkButton(small: true))
        }
    }

    private func takeBack() {
        // Words and files go into the message box again
        if entry.what == "chat.send", let words = entry.with["words"]?.string {
            draft.again(words)
            if let files = entry.files, let chat = entry.with["chat"]?.string { phone.parcels.again(files, in: "with:\(chat)") }
        }
        // An answer goes back to where it was written: into the box, or on the question's card. Into the box too when that isn't open any more
        if entry.isAnswer, let chat = entry.with["chat"]?.string, let request = entry.with["request"]?.string {
            let topic = phone.chat(chat), wasInBox = entry.with["words"] != nil && !topic.several
            if !wasInBox, let question = topic.asks(request) { phone.keep[typed: "answer:\(request)"] = JSON(encoding: question.given(entry.with)) } else { draft.again(entry.wrote, as: .answer(request)) }
        }
        phone.outbox.drop(entry.id)
    }
}

private extension Entry {
    /// It answers a question, and not with one press alone
    var isAnswer: Bool { what == "chat.answer" && with["choice"] == nil }
}
