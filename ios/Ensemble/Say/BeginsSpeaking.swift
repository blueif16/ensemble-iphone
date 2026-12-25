import SwiftUI

extension View {
    /// "New chat" in Control Center and on the Action button: the page hears at once, as after a short press. Nobody holds anything here, so nothing is
    /// asked for: where it can't hear yet, they type.
    func beginsSpeaking(_ saying: Saying, types: @escaping () -> Void) -> some View { modifier(BeginsSpeaking(saying: saying, types: types)) }
}

private struct BeginsSpeaking: ViewModifier {
    let saying: Saying
    let types: () -> Void
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        let begins = ways.speaks && phase == .active
        content.task(id: begins) {
            guard begins else { return }
            await Hearing.shared.wake(phone.tongue)
            if saying.now == nil { if Hearing.shared.ready { saying.press() } else { types() } }
            ways.speaks = false
        }
    }
}
