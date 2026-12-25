import SwiftUI

/// How far the agent is: one piece for each part of its step, and one line where there are more than one could tell apart
struct RunPieces: View {
    let share: RunShown.Share
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Group {
            if share.of > 24 { piece(CGFloat(share.done) / CGFloat(share.of)) } else {
                HStack(spacing: 3) { ForEach(0..<share.of, id: \.self) { piece($0 < share.done ? 1 : 0) } }
            }
        }
        .frame(height: 5).accessibilityHidden(true)
    }

    // One that has been finished fills from the left
    private func piece(_ full: CGFloat) -> some View {
        Capsule().fill(.washDeep).overlay {
            GeometryReader { room in Capsule().fill(.work).frame(width: still && full == 0 ? nil : room.size.width * full).opacity(full == 0 ? 0 : 1) }
        }
    }
}
