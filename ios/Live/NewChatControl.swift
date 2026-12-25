#if os(iOS)
import AppIntents
import SwiftUI
import WidgetKit

/// "New chat" in Control Center, on the lock screen and under the Action button. Its symbol is the bubble of Chats with a voice in it, since New hears at once
/// when it is opened from here (Ensemble/Live/NewChatIntent.swift); ios/dev/live/symbol.mjs has made it.
struct NewChatControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "new-chat") {
            ControlWidgetButton(action: NewChatIntent()) { Label(W.newChat, image: "talk").controlWidgetActionHint(W.newChatHint) }.tint(.you)
        }
        .displayName(LocalizedStringResource(stringLiteral: W.newChat)).description(LocalizedStringResource(stringLiteral: W.newChatHint))
    }
}
#endif
