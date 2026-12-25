import ImageIO
import SwiftUI

/// The printed sky, for how things stand, and nowhere else: behind what waits in the Inbox, open when nothing does, and at the first start. In the dark
/// it is night. It is drawn once and stands. `Sky(.clear(flying: 2, asleep: false))`, behind the page from edge to edge.
struct Sky: View {
    nonisolated enum Kind: Hashable, Sendable {
        /// 470 points at a page's top that scroll with it: the crest of a cloud, and the paper that swallows it
        case behind
        /// Nothing waits. One heron flies for each agent at work, up to three; while the computer is off one stands on a cloud, asleep
        case clear(flying: Int, asleep: Bool)
        /// The first start, where the clouds stand higher
        case start
    }
    let kind: Kind
    /// The clouds come down from above, once: the last thing has been answered
    let sinks: Bool
    init(_ kind: Kind, sinks: Bool = false) { (self.kind, self.sinks) = (kind, sinks) }

    static let high: CGFloat = 470
    /// How far the clouds' own colour goes on over the top, for a page that is drawn down
    private static let over: CGFloat = 600

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.edges) private var edges
    @State private var there = false

    var body: some View {
        GeometryReader { room in
            let (wide, high) = (room.size.width, room.size.height), clouds = Clouds(wide)
            ZStack(alignment: .topLeading) {
                LinearGradient(stops: Gradient.Stop.sky, startPoint: .top, endPoint: .bottom)
                if scheme == .dark { Print("stars").frame(width: 440, height: 480).position(x: wide / 2, y: 240) }
                Group {
                    switch kind {
                    case .behind: clouds.row("crest", from: 104)
                    case .clear: clouds.row("far", from: high - Self.far(high)); clouds.row("near", from: high - Self.near(high))
                    case .start:
                        let shown = min(clouds.high("far") - 40, high * 0.86)
                        clouds.row("far", from: high - shown); clouds.row("near", from: high - shown + 205)
                    }
                }
                .offset(y: sinks && !there && !still ? -420 : 0).opacity(sinks && !there && still ? 0 : 1)
                if scheme == .dark, kind != .behind {
                    Print("moon").frame(width: 60, height: 60).rotationEffect(.degrees(24))
                        .position(x: wide - (kind == .start ? 66 : 70), y: kind == .start ? edges.top + 52 : high * 0.24 + 30)
                }
                Grain()
                if case .clear(let flying, let asleep) = kind {
                    if asleep { Heron(.stands).position(x: wide - 98 * clouds.scale, y: high - Self.far(high) + 132 * clouds.scale) } else {
                        ForEach(Heron.flock.prefix(flying), id: \.kind) { one in
                            Heron(one.kind).position(x: one.x + (wide - 393) / 2, y: high * one.y + one.kind.size.height / 2)
                        }
                    }
                }
                if kind == .behind { LinearGradient(colors: [.paper.opacity(0), .paper], startPoint: .top, endPoint: .bottom).frame(height: 190).offset(y: high - 190) }
            }
            .frame(width: wide, height: high, alignment: .topLeading).clipped()
            .background(alignment: .top) { Gradient.Stop.sky[0].color.frame(height: Self.over).offset(y: -Self.over) }
        }
        .frame(height: kind == .behind ? Self.high : nil)
        .onAppear { withAnimation(.sink) { there = true } }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    // How much of the clouds is seen under an open sky, on any screen
    private static func far(_ high: CGFloat) -> CGFloat { high * 0.53 }
    private static func near(_ high: CGFloat) -> CGFloat { high * 0.53 - 177 }
}

/// Clouds as wide as the screen; where it is wider than a phone they go on beside each other, every other one mirrored, so that they meet
private struct Clouds {
    let many: Int
    let width: CGFloat
    init(_ wide: CGFloat) {
        many = max(1, Int((wide / 440).rounded()))
        width = wide / CGFloat(many)
    }
    /// How large they are, against the phone they were drawn for
    var scale: CGFloat { width / 393 }
    func high(_ name: String) -> CGFloat { width * (name == "crest" ? 460 : name == "far" ? 700 : 660) / 430 }

    func row(_ name: String, from top: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<many, id: \.self) { i in Print(name, night: true).frame(width: width, height: high(name)).scaleEffect(x: i % 2 == 0 ? 1 : -1) }
        }
        .offset(y: top)
    }
}

/// A heron: one that asks stands on the card in front, `Heron(.asks)`
struct Heron: View {
    nonisolated enum Kind: String, Hashable, Sendable {
        case asks, stands, first = "fly-1", second = "fly-2", third = "fly-3"
        var size: CGSize {
            switch self {
            case .asks: CGSize(width: 92, height: 92)
            case .stands: CGSize(width: 108, height: 108)
            case .first: CGSize(width: 128, height: 131)
            case .second: CGSize(width: 88, height: 90)
            case .third: CGSize(width: 66, height: 68)
            }
        }
    }
    /// Where the three fly: their middle on a phone 393 wide, and how far down in the sky
    fileprivate struct Flies { let kind: Kind, x, y: CGFloat }
    fileprivate static let flock = [Flies(kind: .first, x: 112, y: 0.44), Flies(kind: .second, x: 240, y: 0.35), Flies(kind: .third, x: 301, y: 0.48)]

    let kind: Kind
    init(_ kind: Kind) { self.kind = kind }
    var body: some View { Print(kind.rawValue).frame(width: kind.size.width, height: kind.size.height).accessibilityHidden(true) }
}

/// The paper's grain over the whole of it
private struct Grain: View {
    @State private var picture = Prints.has("grain")
    var body: some View {
        // 192 pixels stand for 160 points
        ZStack { if let picture { Image(decorative: picture, scale: 1.2).resizable(resizingMode: .tile) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity).task { if picture == nil { picture = await Prints.get("grain") } }
    }
}

/// A picture of the app's own. `night`: there is another one of it for the dark
private struct Print: View {
    let name: String
    let night: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var shown: (name: String, picture: CGImage)?
    init(_ name: String, night: Bool = false) { (self.name, self.night) = (name, night) }

    var body: some View {
        let its = night && scheme == .dark ? "\(name)-dark" : name
        ZStack { if let picture = shown?.name == its ? shown?.picture : Prints.has(its) ?? shown?.picture { Image(decorative: picture, scale: 1).resizable() } }
            .task(id: its) { if let picture = await Prints.get(its) { shown = (its, picture) } }
    }
}

/// The sky's pictures (Resources/Sky, made from the prototype's own drawings), read away from the main thread and kept as long as the system has the room
private enum Prints {
    nonisolated private final class Held: Sendable {
        let picture: CGImage
        init(_ picture: CGImage) { self.picture = picture }
    }
    private static let held = NSCache<NSString, Held>()

    static func has(_ name: String) -> CGImage? { held.object(forKey: name as NSString)?.picture }
    static func get(_ name: String) async -> CGImage? {
        if let had = has(name) { return had }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"), let picture = await read(url) else { return nil }
        held.setObject(Held(picture), forKey: name as NSString)
        return picture
    }
    @concurrent nonisolated private static func read(_ url: URL) async -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}
