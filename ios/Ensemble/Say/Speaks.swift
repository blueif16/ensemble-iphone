import SwiftUI

extension View {
    /// Belongs once to a page that has the button (`SayButton`): what the person feels, what VoiceOver says when they are done, that all ends when the page
    /// goes or the app is put away, and the way out when the microphone is refused. `away`: something else lies over the page and has that itself.
    /// `types`: they would rather type.
    @ViewBuilder func speaks(_ saying: Saying?, hold: String, away: Bool = false, types: @escaping () -> Void) -> some View {
        if let saying { modifier(Speaks(saying: saying, hold: hold, away: away, types: types)) } else { self }
    }
}

private struct Speaks: ViewModifier {
    let saying: Saying
    let hold: String
    let away: Bool
    let types: () -> Void
    @Environment(Phone.self) private var phone
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .task { await Hearing.shared.wake(phone.tongue) }
            .onChange(of: phase) { if phase == .background { saying.end() } }
            .onDisappear { saying.end() }
            .sensoryFeedback(.impact(weight: .medium), trigger: saying.now != nil) { $1 && !away }
            .sensoryFeedback(.impact(flexibility: .rigid), trigger: saying.slips) { _, _ in saying.now != nil && !away }
            .sensoryFeedback(.impact(weight: .light), trigger: saying.stood) { _, _ in !away }
            .sensoryFeedback(.warning, trigger: saying.tip) { $1 == .nothing && !away }
            .onChange(of: saying.came) { if !away, let came = saying.came { tell(came) } }
            .onChange(of: saying.tip) { if !away, saying.now == nil, let tip = saying.tip { tell(tip) } }
            .onChange(of: Hearing.shared.coming) { if !away, let words = Hearing.shared.coming { say(words) } }
            .modifier(MicOff(saying: saying, away: away, types: types))
    }

    private func tell(_ came: Saying.Came) {
        if came.isGone { return say(W.removed) }
        // What went wrong is said with the note, and not over it
        if let words = came.words { say([came.called, words, saying.tip == .broke(some: true) ? W.brokeOff : nil].compactMap { $0 }.joined(separator: ". ")) }
    }
    private func tell(_ tip: Saying.Tip) {
        switch tip {
        case .broke(some: true): break
        case .nothing: say(W.heardNothing)
        default: say(tip.words(hold: hold))
        }
    }
    private func say(_ words: String) { AccessibilityNotification.Announcement(words).post() }
}

/// The sheet that says how the microphone is turned on
private struct MicOff: ViewModifier {
    let saying: Saying
    let away: Bool
    let types: () -> Void
    @State private var typing = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding { saying.isRefused && !away } set: { saying.isRefused = $0 }) {
            // The keyboard comes when the sheet is gone
            if typing { types() }
            typing = false
        } content: {
            MicOffSheet { typing = true }
        }
    }
}

private struct MicOffSheet: View {
    let types: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(W.micOff, fits: true) {
            Text(W.micOffBody).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge)
            Ends {
                Button(W.openSettings) { openSettings(); dismiss() }.buttonStyle(TintedButton(wide: true))
                Button(W.typeIt) { types(); dismiss() }.buttonStyle(TintedButton(wide: true))
            }
        }
    }
}
