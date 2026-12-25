import SwiftUI

/// A logo as its paths, one over the other
nonisolated struct Mark: Sendable {
    nonisolated enum Fill: Sendable { case words, plain(Color), faint(Double) }
    nonisolated struct Part: Sendable {
        let path: Path
        let fill: Fill
        init(_ d: String, _ fill: Fill = .words, evenOdd: Bool = false, line: CGFloat? = nil) {
            let path = Path(svg: d)
            self.path = line.map { path.strokedPath(StrokeStyle(lineWidth: $0)) } ?? (evenOdd ? path.normalized(eoFill: true) : path)
            self.fill = fill
        }
    }
    let box: CGRect
    let parts: [Part]
}

/// An agent's own logo, in the colour of the words around it, by the name the computer gives it: `Logo(chat.agent)`. One without a logo here gets the
/// robot. Like the icons it doesn't grow with the text.
struct Logo: View {
    private let agent: String?
    private let size: CGFloat
    init(_ agent: String?, _ size: CGFloat = Size.mark) { (self.agent, self.size) = (agent, size) }

    private static let marks: [(String, Mark)] = [
        ("pi", .pi),
    ]

    var body: some View {
        let name = (agent ?? "").lowercased()
        if let mark = Self.marks.first(where: { name.hasPrefix($0.0) })?.1 { MarkView(mark: mark, size: size) } else { FixedIcon(.robot, size) }
    }
}

/// The app's mark, without a tile, on the page's own ground: `AppMark()`. `size` in points
struct AppMark: View {
    var size: CGFloat = 48
    var body: some View { MarkView(mark: .ensemble, size: size) }
}

private struct MarkView: View {
    let mark: Mark
    let size: CGFloat

    var body: some View {
        ZStack {
            ForEach(mark.parts.indices, id: \.self) { i in
                let part = mark.parts[i], shape = Drawn(path: part.path, box: mark.box)
                switch part.fill {
                case .words: shape
                case .plain(let color): shape.fill(color)
                case .faint(let much): shape.opacity(much)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
