import SwiftUI

/// On the person's page: whether agents stand on this phone's lock screen while they work. It says what Apple learns by it before it is on.
struct LockSwitch: View {
    @Environment(Phone.self) private var phone
    /// What it is being switched to, as with the notifications beside it
    @State private var turning: Bool?

    var body: some View {
        let lock = phone.lockScreen, state = lock.state, reached = phone.account.reached
        if state != .none {
            VStack(alignment: .leading, spacing: 0) {
                SwitchRow(W.lockScreen, about: state == .refused ? W.lockRefused : lock.said ?? W.lockBody, on: turning ?? (state == .on), turn: turn)
                    .padding(.horizontal, Space.edge).disabled(!reached || state == .refused).allowsHitTesting(turning == nil)
                if state == .refused { Button(action: openSettings) { ItemRow(W.openSettings, icon: .right) }.buttonStyle(RowButton()) }
            }
            .animation(.ease, value: state)
            .onChange(of: lock.said) { if let said = lock.said { AccessibilityNotification.Announcement(said).post() } }
        }
    }

    private func turn() {
        guard turning == nil else { return }
        let on = phone.lockScreen.state != .on
        turning = on
        Task {
            if on { await phone.lockScreen.turnOn() } else { await phone.lockScreen.turnOff() }
            turning = nil
        }
    }
}
