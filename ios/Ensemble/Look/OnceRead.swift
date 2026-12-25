import SwiftUI

extension View {
    /// What answers, stops or takes something away does it only once that could be read: `Button(W.approve) { … }.buttonStyle(MainButton()).onceRead(version)`. What
    /// has just come, or has moved, may lie under a finger that was coming down for something else, or under the second of two quick taps. So for a second it does
    /// nothing. It looks as ever meanwhile, or each page would open with grey buttons. `its`: what it is about; while there is nothing it answers at once.
    func onceRead(_ its: (some Equatable)?) -> some View { modifier(OnceRead(its: its)) }
    /// The same for one that is always about the same thing, on a sheet or a page that has just opened
    func onceRead() -> some View { onceRead(true) }

    /// On a page that scrolls and has such buttons: what a person moves themselves they see coming
    func scrolledByHand() -> some View { modifier(ScrolledByHand()) }
}

private struct OnceRead<Its: Equatable>: ViewModifier {
    let its: Its?
    /// What it was about when it had stood there long enough, and how often it had moved by then
    @State private var read: Stands?
    @State private var moved = 0
    @Environment(\.isEnabled) private var enabled
    @Environment(\.hand) private var hand

    private struct Stands: Equatable { let its: Its?, moved: Int }

    func body(content: Content) -> some View {
        let now = Stands(its: its, moved: moved), isNew = its != nil && read != now
        content.disabled(isNew).environment(\.isNew, isNew && enabled)
            .onGeometryChange(for: CGPoint.self) {
                let at = $0.frame(in: .global).origin
                return CGPoint(x: at.x.rounded(), y: at.y.rounded())
            } action: { _ in if hand?.scrolls != true { moved += 1 } }
            .task(id: now) {
                if its != nil, (try? await Task.sleep(for: .seconds(1))) == nil { return }
                read = now
            }
    }
}

extension ScrollPhase {
    /// A finger moves the page, or it still runs on from one
    var byHand: Bool { self != .idle && self != .animating }
}

private final class Hand { var scrolls = false }

private struct ScrolledByHand: ViewModifier {
    @State private var hand = Hand()
    func body(content: Content) -> some View {
        content.onScrollPhaseChange { hand.scrolls = $1.byHand }.environment(\.hand, hand)
    }
}

private extension EnvironmentValues {
    nonisolated struct HandKey: EnvironmentKey { static let defaultValue: Hand? = nil }
    var hand: Hand? {
        get { self[HandKey.self] }
        set { self[HandKey.self] = newValue }
    }
}
