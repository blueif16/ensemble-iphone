import SwiftUI

/// A step of a workflow that waits for the person, or one that they look at again
struct StepScreen: View {
    let chat, step: String
    @Environment(Phone.self) private var phone
    @State private var desk: StepDesk?

    var body: some View {
        let topic = phone.chat(chat)
        DraftPage(desk: topic.error == nil ? desk : nil, way: .step(chat: chat, step: step), title: topic.chat?.title ?? "", says: topic.error.map { $0.words.isEmpty ? W.goneChat : $0.words })
            .watching(chat: chat)
            .unseen(unless: topic.chat != nil || topic.error != nil, of: phone.whose(chat))
            .onAppear { if desk == nil { desk = StepDesk(phone, chat: chat, step: step) } }
            .onChange(of: topic.workflow, initial: true) { desk?.look() }
            .onChange(of: desk == nil) { desk?.look() }
    }
}
