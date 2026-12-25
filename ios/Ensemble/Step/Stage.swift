import SwiftUI

extension EnvironmentValues {
    nonisolated private struct Highest: EnvironmentKey { static let defaultValue: CGFloat = 510 }
    /// How high a picture in a page may get: most of the page, whichever way the phone is held
    var highest: CGFloat {
        get { self[Highest.self] }
        set { self[Highest.self] = newValue }
    }
}

/// Where the film or the picture lies on the screen. It is only asked for when the page goes, so nothing is drawn anew while it grows into its place
final class Lying { var at = CGRect.zero }

/// The room of a film or a picture: the whole width, as high as its shape asks for, up to `most` and to what there is
nonisolated struct StageRoom: Layout {
    let shape: CGFloat
    let most: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 390
        return CGSize(width: width, height: min(width / max(shape, 0.1), most, proposal.height ?? .infinity))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// The paper that a draft's words stand on: round where it lies on the table, and past the phone's own edge and the keyboard it goes on. `beside`: it lies
/// at the table's side, on a phone on its side. Without a table it is the whole page, also under the bar.
nonisolated struct Leaf: Shape {
    var onTable = true, beside = false
    var radius = Radius.card
    func path(in room: CGRect) -> Path {
        let far: CGFloat = 500, its = CGRect(x: room.minX, y: room.minY - (onTable ? 0 : far), width: room.width + (beside ? far : 0), height: room.height + (onTable ? far : 2 * far))
        return UnevenRoundedRectangle(topLeadingRadius: onTable ? radius : 0, topTrailingRadius: onTable && !beside ? radius : 0, style: .continuous).path(in: its)
    }
}

/// The spots of the notes on a picture, which it lies over exactly
struct Spots: View {
    let pins: [Pin]

    var body: some View {
        GeometryReader { room in
            ForEach(pins) { pin in
                if let at = pin.spot { Spot().position(x: room.size.width * at.x / 100, y: room.size.height * at.y / 100) }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// A ring round the place, dark at both its edges so that it is seen on any picture
private struct Spot: View {
    var body: some View {
        Circle().strokeBorder(.you, lineWidth: 3).frame(width: 36, height: 36).background { Circle().inset(by: -1.5).strokeBorder(.overPicture, lineWidth: 6) }
    }
}

/// A round button on what is dark by itself. In a bar the system gives it its glass, over a film it floats: `.floats(in: .circle, tint: .onDark, answers: true)`
struct WhiteButton: View {
    let icon: AppIcon.Name
    let words: String
    let act: () -> Void
    init(_ icon: AppIcon.Name, _ words: String, act: @escaping () -> Void) { (self.icon, self.words, self.act) = (icon, words, act) }

    var body: some View {
        Button(action: act) { FixedIcon(icon).foregroundStyle(.white).frame(width: Size.touch, height: Size.touch).contentShape(.circle) }
            .buttonStyle(CardButton()).accessibilityLabel(words)
    }
}
nonisolated extension Color {
    /// Under such a button
    static let onDark = Color.white.opacity(0.18)
}

/// Words on a picture or a film: what can be done there, or why it isn't there
struct OnPicture: View {
    let words: String
    var body: some View {
        Text(words).type(.small).barLetters().foregroundStyle(.white).multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 6).background(.overPicture, in: .rect(cornerRadius: 18, style: .continuous)).padding(12)
    }
}

extension View {
    /// A tap, with its place and the size of what was tapped
    func onTouch(_ act: @escaping (CGPoint, CGSize) -> Void) -> some View { modifier(Touched(act: act)) }
}
private struct Touched: ViewModifier {
    let act: (CGPoint, CGSize) -> Void
    @State private var size = CGSize.zero
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .onTapGesture(coordinateSpace: .local) { at in if size.width > 0, size.height > 0, CGRect(origin: .zero, size: size).contains(at) { act(at, size) } }
    }
}
