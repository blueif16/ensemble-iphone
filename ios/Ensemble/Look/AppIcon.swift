import SwiftUI

/// One of the app's icons, in the colour of the words around it: `FixedIcon(.pen)`, 24 points, whatever the person's text size
struct FixedIcon: View {
    let name: AppIcon.Name
    let size: CGFloat

    init(_ name: AppIcon.Name, _ size: CGFloat = Size.icon) { (self.name, self.size) = (name, size) }

    var body: some View {
        Drawn(path: AppIcon.path(name), box: CGRect(x: 0, y: 0, width: 24, height: 24)).frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// The icons themselves
enum AppIcon {
    nonisolated enum Name: String, CaseIterable, Sendable {
        case robot, hand, list, bang, play, pause, stop, up, down, right, back, close, check, plus, more, search, inbox,
            chat, pen, folder, flow, film, picture, page, full, loud, mute, computer, pin, web, bell, share, huApprove, huChoose,
            huAnswer, huReview, huDo, huStop, person, mic, camera, photo
    }
    nonisolated enum Part: Sendable {
        case line(String, CGFloat = 1.75), full(String)
    }

    // Each icon is worked out once, into one outline: what crosses in it is drawn once also when it is see-through
    private static var made: [Name: Path] = [:]
    static func path(_ name: Name) -> Path {
        if let path = made[name] { return path }
        var all = Path()
        for part in name.parts {
            switch part {
            case .line(let d, let width):
                let path = Path(svg: d).strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                all = all.isEmpty ? path : all.union(path)
            case .full(let d):
                let path = Path(svg: d).normalized(eoFill: true)
                all = all.isEmpty ? path : all.union(path)
            }
        }
        made[name] = all
        return all
    }

    private static var pictures: [Name: CGImage] = [:]
    /// The same as a picture, for a row of the system's menus, which draw no shapes: `Label { Text(words) } icon: { AppIcon.picture(.photo, of: words) }`.
    /// With a picture that says it is only decoration the menu hides the whole row from VoiceOver, so it says the row's words
    static func picture(_ name: Name, of words: String) -> Image {
        if pictures[name] == nil {
            let sheet = ImageRenderer(content: FixedIcon(name, 20).foregroundStyle(.black))
            sheet.scale = 3
            pictures[name] = sheet.cgImage
        }
        guard let its = pictures[name] else { return Image(size: .zero) { _ in } }
        return Image(its, scale: 3, label: Text(words)).renderingMode(.template)
    }
}
