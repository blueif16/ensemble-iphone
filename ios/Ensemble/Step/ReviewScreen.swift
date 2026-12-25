import SwiftUI

/// A file that an agent waits with (`ensemble review`), answered from the phone as from the app's window. The first answer anywhere counts.
struct ReviewScreen: View {
    let id: String
    @Environment(Phone.self) private var phone
    /// It stays when the ask is over. It may come a moment after the page opens.
    @State private var desk: StepDesk?
    /// The name of the chat it is in
    @State private var title: String?

    var body: some View {
        let its = phone.whose(id), asked = phone.asks.get(id)
        DraftPage(desk: desk, way: .review(id), title: title ?? W.review, says: asked != nil || its.state == .connecting ? W.oneMoment : its.live ? W.reviewGone : its.listed ? W.onlyOn(its.name, its.since.map(W.hour)) : W.notYours(its.name))
            .onChange(of: asked, initial: true) {
                if let desk { if asked == nil { desk.ended() } } else if let review = asked?.msg { // else answered somewhere else
                    desk = StepDesk(phone, review: review, id: id)
                    title = phone.chats.first { $0.id == review.thread_id }?.title
                }
            }
            .onDisappear { phone.outbox.inFront = nil }
    }
}
