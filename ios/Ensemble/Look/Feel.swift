import SwiftUI

nonisolated extension Animation {
    /// What gives way under a finger, comes or goes
    static let ease = timingCurve(0.2, 0.8, 0.2, 1, duration: 0.2)
    /// What goes from one place to another: the places when they draw back, a pill, a sheet's part
    static let settle = timingCurve(0.2, 0.8, 0.2, 1, duration: 0.4)
    /// What rises into the page: the next card when one is answered
    static let rise = timingCurve(0.2, 0.8, 0.2, 1, duration: 0.52)
    /// A picture into its page, an answer into the pill
    static let grow = timingCurve(0.25, 0.85, 0.25, 1, duration: 0.5)
    /// The clouds, when the last thing is answered
    static let sink = timingCurve(0.3, 0, 0.1, 1, duration: 1.1)
}

extension AnyTransition {
    /// What floats comes from a little below, a card from further; `still`: with Reduce Motion it only appears
    static func floats(from: CGFloat = 16, still: Bool) -> AnyTransition { still ? .opacity : .offset(y: from).combined(with: .opacity) }
}

/// How far a thing is over the page: a card lies on it, what floats is over everything
nonisolated enum Lift { case none, card, floats }

extension View {
    /// Cut to a card's corners, on a card's ground: `VStack { … }.onCard()`. What is washed in it is a little lighter in the dark.
    func onCard(radius: CGFloat = Radius.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return environment(\.onCard, true).clipShape(shape).background { shape.fill(.raised).lifted(.card) }
    }

    /// The shadow of a shape: give it to the shape and not to what is in it
    @ViewBuilder func lifted(_ lift: Lift) -> some View {
        // SwiftUI's radius is half of CSS's blur
        switch lift {
        case .none: self
        case .card: shadow(color: .thrown(0.05, 0), radius: 0.5, y: 1).shadow(color: .thrown(0.1, 0.3), radius: 16, y: 12)
        case .floats: shadow(color: .thrown(0.06, 0), radius: 1, y: 1).shadow(color: .thrown(0.14, 0.45), radius: 14, y: 10)
        }
    }

    /// What can be pressed or written in, washed: lighter on a card
    func washed(in shape: some Shape) -> some View { modifier(Washed(shape: shape)) }
}

private struct Washed<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.onCard) private var onCard
    func body(content: Content) -> some View { content.background(onCard ? Color.washOnCard : .wash, in: shape) }
}

nonisolated extension Color {
    fileprivate static func thrown(_ light: Double, _ dark: Double) -> Color { Color(light: 0x121E20, light, dark: 0x040712, dark) }
}

extension EnvironmentValues {
    nonisolated private struct OnCard: EnvironmentKey { static let defaultValue = false }
    /// Whether this lies on a card
    var onCard: Bool {
        get { self[OnCard.self] }
        set { self[OnCard.self] = newValue }
    }
}
