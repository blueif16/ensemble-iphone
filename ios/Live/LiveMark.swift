import SwiftUI

/// The app's mark in the colour of the words around it. While an agent works nothing may be orange, so its five faces are told apart by how much of the colour
/// they have.
struct LiveMark: View {
    var high: CGFloat = 23
    private static let much = [0.72, 0.42, 0.86, 0.5, 1]

    var body: some View {
        ZStack {
            ForEach(Self.much.indices, id: \.self) { i in
                Drawn(path: Mark.ensemble.parts[i].path, box: CGRect(x: 46, y: 34, width: 164, height: 188)).opacity(Self.much[i])
            }
        }
        .frame(width: high * 164 / 188, height: high).accessibilityHidden(true)
    }
}
