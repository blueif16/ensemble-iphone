import SwiftUI

extension View {
    /// A note that was just said lies on a deeper ground for a moment, so the eye finds it
    func lands(_ isNew: Bool) -> some View { modifier(Lands(isNew: isNew)) }
}

private struct Lands: ViewModifier {
    let isNew: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var isOld = false

    func body(content: Content) -> some View {
        content
            .background { RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous).fill(.washDeep).opacity(isNew && !isOld && !still ? 1 : 0).padding(.horizontal, -Space.card) }
            .onAppear { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9)) { isOld = true } }
    }
}
