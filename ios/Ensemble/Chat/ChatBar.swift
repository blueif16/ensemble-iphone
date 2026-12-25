import SwiftUI

/// The bar over a chat: its name, and under "More" whose work it is, on which computer, and what can be done with it
struct ChatBar: ViewModifier {
    let topic: ChatTopic
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @State private var acts = ChatActs()

    func body(content: Content) -> some View {
        content.topBar(topic.chat?.title ?? "") { if let chat = topic.chat, phone.whose(topic.id).listed { more(chat) } }.chatActs(acts)
    }

    private func more(_ chat: Chat) -> some View {
        let its = phone.whose(topic.id)
        return Menu {
            Section(chat.agent.isEmpty || its.name.isEmpty ? chat.agent + its.name : W.onComputer(chat.agent, its.name)) { ChatMenu(chat: chat, acts: acts) { if ways.here == .chat(chat.id) { ways.back() } } }
        } label: { FixedIcon(.more).foregroundStyle(.ink).frame(width: Size.touch, height: Size.touch).contentShape(.circle) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel(W.more)
    }
}
