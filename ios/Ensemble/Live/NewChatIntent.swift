import AppIntents

/// "New chat" as one of the phone's controls: in Control Center, on the lock screen, under the Action button. iOS brings the app to the front and runs it
/// there. It carries nothing of the person's: what they say then only the app hears. The extension draws the button (ios/Live/), so both have this file.
@available(macOS 26.0, *)
nonisolated struct NewChatIntent: AppIntent {
    static let title: LocalizedStringResource = "New chat" // as `W.newChat`; Xcode reads it before the app runs, so it has to stand here
    static let supportedModes: IntentModes = .foreground

    @MainActor func perform() async throws -> some IntentResult {
        NewChatPress.shared.press()
        return .result()
    }
}

/// The press waits here until the app knows whether it can begin a chat
final class NewChatPress {
    static let shared = NewChatPress()
    private var waits = false
    var goes: (() -> Void)? {
        didSet {
            guard waits, let goes else { return }
            waits = false
            goes()
        }
    }
    func press() { if let goes { goes() } else { waits = true } }
}
