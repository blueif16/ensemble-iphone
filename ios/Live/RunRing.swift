import SwiftUI

/// The same for the least room, beside the phone's camera: a ring, and in it whose it is
struct RunRing: View {
    let share: RunShown.Share
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            Circle().inset(by: 1.5).stroke(.work.opacity(0.26), lineWidth: 3)
            // A little of it is there from the beginning
            Circle().inset(by: 1.5).trim(from: 0, to: max(0.02, CGFloat(share.done) / CGFloat(share.of)))
                .stroke(.work, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            LiveMark(high: 11.5).foregroundStyle(.ink)
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}
