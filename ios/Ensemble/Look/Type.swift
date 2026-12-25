import SwiftUI

nonisolated enum Face: String {
    case regular = "Commissioner-Regular", medium = "Commissioner-Medium", semibold = "Commissioner-SemiBold"
    case title = "Newsreader-Display"

    /// How high a line of its letters is by itself, in letters' sizes (the font's `hhea` table)
    var own: CGFloat { self == .title ? 1 : 1.223 }
}

/// What a text is. There are eight kinds, and every text in the app is one of them. Newsreader says what a screen, a card or a sheet is about, and an
/// agent's question; Commissioner says everything else. Sizes are for the phone's usual text size and grow with it, the large ones less.
nonisolated enum Kind: Sendable {
    /// What a place says, 40
    case screen
    /// What a card or a sheet is about, and an agent's question, 28
    case title
    /// Over a page that was opened, and over a part of one, 21
    case head
    /// 17, and the same where it counts: a row's name, a button
    case body, strong
    /// 17 with more room between the lines: what an agent wrote
    case text
    /// Under a row's name, 15
    case small
    /// Under a place's icon, 13. It doesn't grow: the bar has to stay whole.
    case tab

    var face: Face {
        switch self {
        case .screen, .title, .head: .title
        case .strong, .tab: .medium
        case .body, .text, .small: .regular
        }
    }
    var size: CGFloat {
        switch self {
        case .screen: 40
        case .title: 28
        case .head: 21
        case .body, .strong, .text: 17
        case .small: 15
        case .tab: 13
        }
    }
    /// How high a line is, in letters' sizes
    var line: CGFloat {
        switch self {
        case .screen: 1.05
        case .title: 1.143
        case .head: 1.24
        case .body, .strong: 24 / 17
        case .text: 26 / 17
        case .small: 1.4
        case .tab: 16 / 13
        }
    }
    /// How much closer the letters stand, in letters' sizes
    var close: CGFloat {
        switch self {
        case .screen: -0.035
        case .title: -0.02
        case .head: -0.01
        default: 0
        }
    }
    /// What it grows with. At the largest setting 17 comes to 53, a screen's 40 to 70.
    var grows: Font.TextStyle {
        switch self {
        case .screen: .largeTitle
        case .title: .title
        case .head: .title2
        default: .body
        }
    }
}

nonisolated extension Font {
    static func of(_ kind: Kind) -> Font {
        kind == .tab ? .custom(kind.face.rawValue, fixedSize: kind.size) : .custom(kind.face.rawValue, size: kind.size, relativeTo: kind.grows)
    }
    /// Commands and paths, in the system's own fixed-width letters
    static let code = Font.system(.subheadline, design: .monospaced)
}

extension View {
    /// Words as what they are: `Text(chat.title).type(.strong)`. Half of what a line is higher than its letters stands above the first line and under the
    /// last, as in CSS.
    func type(_ kind: Kind) -> some View { modifier(Typeset(kind)) }
}

extension View {
    /// For what floats over a page: from here on its letters don't grow, so that the page keeps its room, and one that is held shows its words large, as a
    /// phone's own bars do
    func barLetters() -> some View { dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityShowsLargeContentViewer() }
}
nonisolated extension DynamicTypeSize {
    /// How many lines the words of `usual` ones may take. With the largest letters about a third as many stand in one
    func lines(_ usual: Int) -> Int { isAccessibilitySize ? 3 * usual : usual }
}

private struct Typeset: ViewModifier {
    @ScaledMetric private var grown: CGFloat
    private let kind: Kind
    init(_ kind: Kind) {
        self.kind = kind
        _grown = ScaledMetric(wrappedValue: kind.size, relativeTo: kind.grows)
    }

    func body(content: Content) -> some View {
        let size = kind == .tab ? kind.size : grown, over = (kind.line - kind.face.own) * size
        let set = content.font(.of(kind)).tracking(kind.close * size).lineSpacing(max(0, over)).padding(.vertical, over / 2)
        if kind.face == .title { set.textRenderer(Whole(over: size * 0.25)) } else { set }
    }
}

/// Newsreader's lines are lower than its Å and Ö: the letters get room to be drawn in, and the lines stay as close as they are.
nonisolated private struct Whole: TextRenderer {
    let over: CGFloat
    var displayPadding: EdgeInsets { EdgeInsets(top: over, leading: over, bottom: over, trailing: over) }
    func draw(layout: Text.Layout, in context: inout GraphicsContext) { for line in layout { context.draw(line) } }
}

/// What a screen, a card or a part of a page is about, in lines of about the same length: `Heading(W.waits(3))`, `Heading(title, .title)`
struct Heading: View {
    let words: String
    let kind: Kind
    init(_ words: String, _ kind: Kind = .screen) { (self.words, self.kind) = (words, kind) }

    var body: some View {
        Balanced { Text(words).type(kind) }.foregroundStyle(.ink).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// One text, no wider than it needs to be for as many lines as it has anyway (`text-wrap: balance`). For a text without a `lineLimit`.
nonisolated struct Balanced: Layout {
    struct Found { var room: CGFloat = -1, size = CGSize.zero }
    func makeCache(subviews: Subviews) -> Found { Found() }
    func updateCache(_ found: inout Found, subviews: Subviews) { found = Found() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache found: inout Found) -> CGSize {
        guard let words = subviews.first else { return .zero }
        guard let room = proposal.width, room.isFinite, room > 0 else { return words.sizeThatFits(proposal) }
        if found.room == room { return found.size }
        var size = words.sizeThatFits(ProposedViewSize(width: room, height: nil))
        if size.height > words.sizeThatFits(.unspecified).height {
            var least: CGFloat = 0
            while size.width - least > 2 {
                let half = (least + size.width) / 2, its = words.sizeThatFits(ProposedViewSize(width: half, height: nil))
                if its.height > size.height { least = half } else { size.width = min(half, size.width) }
            }
            size.width = min(room, size.width + 1)
        }
        found = Found(room: room, size: size)
        return size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Found) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
