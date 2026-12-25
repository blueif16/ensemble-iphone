import SwiftUI

/// The pill that says how far an agent is, grown to a card that offers to show the same on the lock screen. It stands there once: either answer closes it, and so
/// does going on to another page.
struct LockOffer: View {
    /// The pill as it was
    let pill: GoesOn<AgentRing, EmptyView>
    let goes: () -> Void
    @Environment(Phone.self) private var phone
    @State private var turning = false

    var body: some View {
        let lock = phone.lockScreen
        VStack(alignment: .leading, spacing: 0) {
            Button(action: goes) { pill }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 4) {
                Heading(W.lockAsk, .head)
                Text(lock.state == .refused ? W.lockRefused : lock.said ?? W.lockAskBody).type(.small).foregroundStyle(.ink2)
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 14)
            HStack(spacing: Space.card) {
                Button(W.notNow) { lock.offered() }
                Button(W.showIt, action: shows)
            }
            .buttonStyle(TintedButton(wide: true)).disabled(turning).onceRead().padding(.horizontal, Space.beside)
        }
        .padding(.bottom, Space.beside)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // all of it stays on the screen, over the places
        .floats(in: RoundedRectangle(cornerRadius: Radius.button, style: .continuous))
        .accessibilityElement(children: .contain)
        .onChange(of: lock.said) { if let said = lock.said { AccessibilityNotification.Announcement(said).post() } }
        .onDisappear { lock.offered() }
    }

    // As the switch on the person's page does it (LockSwitch.swift). Where it doesn't come through, the card says why
    private func shows() {
        turning = true
        Task {
            await phone.lockScreen.turnOn()
            turning = false
            if phone.lockScreen.state == .on, phone.lockScreen.said == nil { phone.lockScreen.offered() }
        }
    }
}
