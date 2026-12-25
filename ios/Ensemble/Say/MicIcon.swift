import SwiftUI

/// The microphone, drawn as the app's icons are (24 × 24, a line of 1.75)
struct MicIcon: View {
    var size = Size.icon
    private static let path = Path(svg: "M12 3a3 3 0 0 0-3 3v5a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3zM5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21")
        .strokedPath(StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))

    var body: some View {
        Drawn(path: Self.path, box: CGRect(x: 0, y: 0, width: 24, height: 24)).frame(width: size, height: size).accessibilityHidden(true)
    }
}
