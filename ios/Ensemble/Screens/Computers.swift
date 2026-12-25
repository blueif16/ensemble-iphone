import SwiftUI

/// The person's own page: who they are, their computers, and what this phone does for them: whether it rings, how long it keeps what they showed it, and
/// that it is connected at all.
struct ComputersScreen: View {
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    var body: some View {
        Paper {
            VStack(alignment: .leading, spacing: 0) {
                AccountRow()
                PartHead(W.yourComputers)
                if phone.isOffline { Text(W.offline).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.vertical, 8) }
                ForEach(phone.computers) { ComputerItem(its: $0) }
                if phone.account.known?.rights == "everything" {
                    Button { ways.go(.join) } label: { ItemRow(W.addDevice, icon: .plus) }.buttonStyle(RowButton())
                }
                PartHead(W.thisPhone)
                NotifyItems()
                LockSwitch()
                KeepItem()
                TongueItem()
                DisconnectItem()
                PolicyLink().padding(.horizontal, Space.edge).padding(.top, 24)
            }
            .padding(.top, Space.edge).padding(.bottom, 48)
        }
        .topBar(W.yourComputer, shown: false)
        .watching(.machine)
    }
}

/// One computer and whether it is there. What it is opens under its name.
private struct ComputerItem: View {
    let its: Computer
    @Environment(Phone.self) private var phone
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var opens = false

    var body: some View {
        let all = facts, from = seen
        VStack(alignment: .leading, spacing: 0) {
            if all.isEmpty, from == nil { row() } else {
                Button { withAnimation(still ? nil : .ease) { opens.toggle() } } label: { row(icon: .right) }.buttonStyle(RowButton()).accessibilityValue(W.details(opens))
                if opens {
                    VStack(alignment: .leading, spacing: 6) {
                        if let from { Text(from).type(.small).foregroundStyle(.ink2) }
                        ForEach(all, id: \.name) { FactLine(name: $0.name, words: $0.words) }
                    }
                    .padding(.horizontal, Space.edge).padding(.top, 4).padding(.bottom, 12).transition(.opacity)
                }
            }
        }
    }

    private func row(icon: AppIcon.Name? = nil) -> some View {
        ItemRow(its.name, about: differs, value: differs == nil ? stands : nil, in: its.live ? .done : .ink2, icon: icon, turned: opens ? -90 : 90)
    }

    private var stands: String {
        if its.live { return W.connected }
        if its.why != .off, its.why != .offline { return W.connecting }
        return since.map(W.offSince) ?? W.notReachable
    }
    /// Since when it is off, as far as the workspace knows
    private var since: String? { its.off && its.why == .off ? its.since.map(W.hour) : nil }

    /// Its version and this app's don't fit
    private var differs: String? {
        switch its.state {
        case .newer: sentences(W.newerTitle(its.name), W.newerBody)
        case .older: sentences(W.olderTitle(its.name), W.olderBody)
        default: nil
        }
    }

    /// From when is what the app shows of it, unless that is said already
    private var seen: String? {
        guard !its.live, since == nil, let heard = its.heard else { return nil }
        return W.seenAt(W.hour(heard))
    }

    private var facts: [(name: String, words: String)] {
        let machine = phone.machines.first { Far.placeOf($0.id) == its.id }, rights = phone.account.known?.rights.flatMap { W.rights[$0] }
        let all: [(name: String, words: String)] = [
            (W.system, machine?.system ?? ""), (W.graphics, machine?.graphics ?? ""), (W.agents, machine?.agents.joined(separator: ", ") ?? ""), (W.thisPhone, rights ?? ""),
        ]
        return all.filter { !$0.words.isEmpty }
    }
}

/// Whether this phone rings when something waits for the person
private struct NotifyItems: View {
    @Environment(Phone.self) private var phone
    /// What it is being switched to. The switch stands there at once, and goes back with the reason when it doesn't come through
    @State private var turning: Bool?
    @State private var tests = false

    var body: some View {
        let notify = phone.notify, state = notify.state, reached = phone.account.reached
        VStack(alignment: .leading, spacing: 0) {
            SwitchRow(W.notify, about: about(state, reached), on: turning ?? (state == .on), turn: turn)
                .padding(.horizontal, Space.edge).disabled(!reached || state == .none || state == .refused).allowsHitTesting(turning == nil)
            if state == .refused { Button(action: openNotificationSettings) { ItemRow(W.openSettings, icon: .right) }.buttonStyle(RowButton()) }
            if state == .on, turning == nil {
                Button(action: test) { ItemRow(W.notifyTest, value: !tests && notify.said == W.notifySent ? W.sent : nil, busy: tests) }
                    .buttonStyle(RowButton()).disabled(!phone.account.live)
            }
        }
        .animation(.ease, value: state)
        .onChange(of: notify.said) { if let said = notify.said { AccessibilityNotification.Announcement(said).post() } }
    }

    private func about(_ state: Notify.State, _ reached: Bool) -> String {
        if state == .refused { return W.notifyRefused }
        if !reached { return W.notifyNeeds }
        return phone.notify.said.flatMap { $0 == W.notifySent ? nil : $0 } ?? W.notifyBody
    }

    private func turn() {
        guard turning == nil else { return }
        let on = phone.notify.state != .on
        turning = on
        Task {
            if on { await phone.notify.turnOn() } else { await phone.notify.turnOff() }
            turning = nil
        }
    }
    private func test() {
        guard !tests else { return }
        tests = true
        Task {
            await phone.notify.test()
            tests = false
        }
    }
}

/// How long chats and pictures stay on this phone. Nothing is one of the choices.
private struct KeepItem: View {
    @Environment(Phone.self) private var phone
    @State private var opens = false

    var body: some View {
        let keep = phone.keep, value = keep.none ? W.keepsNone : W.days(keep.days)
        Button { opens = true } label: { ItemRow(W.keepFor, value: value) }.buttonStyle(RowButton())
            .sensoryFeedback(.selection, trigger: value)
            .sheet(isPresented: $opens) { KeepSheet() }
    }
}
private struct KeepSheet: View {
    @Environment(Phone.self) private var phone
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let keep = phone.keep
        SheetPage(W.keepFor, fits: true) {
            Text(W.keepBody).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.bottom, 12)
            ForEach(Keep.choices, id: \.self) { days in
                choice(W.days(days), picked: !keep.none && keep.days == days) {
                    keep.set(days: days)
                    keep.set(none: false)
                }
            }
            choice(W.keepNone, about: W.keepNoneBody, picked: keep.none) { keep.set(none: true) }
        }
    }

    private func choice(_ words: String, about: String? = nil, picked: Bool, pick: @escaping () -> Void) -> some View {
        Button {
            pick()
            dismiss()
        } label: { ItemRow(words, about: about, icon: picked ? .check : nil) }
            .buttonStyle(RowButton()).onceRead().accessibilityAddTraits(picked ? .isSelected : [])
    }
}

private struct DisconnectItem: View {
    @State private var asks = false

    var body: some View {
        Button { asks = true } label: { ItemRow(W.forget, danger: true) }.buttonStyle(RowButton())
            .sheet(isPresented: $asks) { DisconnectSheet() }
    }
}
private struct DisconnectSheet: View {
    @Environment(Phone.self) private var phone
    @Environment(\.dismiss) private var dismiss
    @State private var goes = false

    var body: some View {
        SheetPage("\(W.forget)?", fits: true) {
            Text(W.forgetBody).type(.body).foregroundStyle(.ink).padding(.horizontal, Space.edge)
            Ends {
                Button(action: go) {
                    HStack(spacing: 8) {
                        if goes { ProgressView().controlSize(.small) }
                        Text(W.forgetGo)
                    }
                }
                .buttonStyle(TintedButton(wide: true, danger: true))
                Button(W.cancel) { dismiss() }.buttonStyle(TintedButton(wide: true))
            }
            .disabled(goes)
        }
        .interactiveDismissDisabled(goes)
    }

    // The computers have a moment to hear of it (Notify.turnOff). What was open is closed by the frame (Main.swift)
    private func go() {
        goes = true
        Task {
            await phone.disconnect()
            dismiss()
        }
    }
}
