import SwiftUI

extension View {
    /// What floats over the page: Liquid Glass, nearly as white as the paper; before it (this Mac's pictures) the same colour with its shadow.
    /// `tint`: for the one button that is filled; `answers`: it gives way under the finger.
    @ViewBuilder func floats(in shape: some InsettableShape = Capsule(style: .continuous), tint: Color? = nil, answers: Bool = false) -> some View {
        if #available(iOS 26, macOS 26, *) {
            glassEffect(.regular.tint(tint ?? .glass).interactive(answers), in: shape)
        } else {
            background { shape.fill(tint ?? .glass).lifted(.floats).overlay { shape.strokeBorder(.glassEdge, lineWidth: 0.5) } }
        }
    }

    /// What stays at a page's top while the page goes under it, as `foot` does at its end
    @ViewBuilder func crown(@ViewBuilder _ bar: () -> some View) -> some View {
        if #available(iOS 26, macOS 26, *) {
            safeAreaBar(edge: .top, spacing: 0, content: bar)
        } else {
            safeAreaInset(edge: .top, spacing: 0) { bar().background(.paper) }
        }
    }
}

/// Glass that stands together, so that the pieces run into each other as they move
struct Floating<Content: View>: View {
    var gap: CGFloat = 10
    @ViewBuilder let content: Content
    var body: some View {
        if #available(iOS 26, macOS 26, *) { GlassEffectContainer(spacing: gap) { content } } else { content }
    }
}
