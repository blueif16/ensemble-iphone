import SwiftUI

extension EnvironmentValues {
    // By hand: `@Entry` is a macro that only Xcode has, and `ios/check.sh` goes without
    nonisolated private struct Wide: EnvironmentKey { static let defaultValue = false }
    /// An iPad or an unfolded iPhone: the places stand in a column at the side, and the page has the rest
    var wide: Bool {
        get { self[Wide.self] }
        set { self[Wide.self] = newValue }
    }
}

extension View {
    /// A place itself: the bar with the places floats over its end, and draws back while one reads on
    func root() -> some View { modifier(PlaceItself()) }
}
private struct PlaceItself: ViewModifier {
    @Environment(\.wide) private var wide
    @Environment(\.edges) private var edges
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    /// How far down it was when the places last came or went
    @State private var from = 0

    /// In steps of four points, so that nothing is worked out for the ones between
    nonisolated private struct Far: Equatable { let down: Int, more: Bool }

    func body(content: Content) -> some View {
        content
            .contentMargins(.bottom, wide ? Space.edge : PlacesBar.room(under: ways.dock.over, edges) - edges.bottom, for: .scrollContent)
            .onScrollGeometryChange(for: Far.self) { Far(down: Int(($0.contentOffset.y + $0.contentInsets.top) / 4), more: $0.contentSize.height + $0.contentInsets.bottom - $0.visibleRect.maxY > 4) } action: { reads($1) }
            .goesUnder(after: 60)
            .withoutBar()
            .onAppear { (from, ways.dock.mini) = (0, false) }
    }

    private func reads(_ now: Far) {
        if now.down < 6 || now.down < from - 2 { small(false) } else if now.down > from + 2, now.more { small(true) }
        if abs(now.down - from) > 2 || now.down < 6 { from = now.down }
    }
    private func small(_ yes: Bool) {
        let mini = yes && !spoken
        if ways.dock.mini != mini { ways.dock.mini = mini }
    }
}

/// A page: what is in it, under each other, on paper, and it scrolls. Rows go from edge to edge, words keep `Space.edge` from it; where the screen is
/// wider than a phone it is a column in the middle. `lazy`: for a list
struct Paper<Content: View>: View {
    var lazy = false
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            Group {
                if lazy { LazyVStack(alignment: .leading, spacing: 0) { content } } else { VStack(alignment: .leading, spacing: 0) { content } }
            }
            .frame(maxWidth: Size.column, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively).background(.paper)
    }
}

/// What a place says at its top, and the way to the person and their computers: `PageHead(W.chats)`
struct PageHead: View {
    let words: String
    init(_ words: String) { self.words = words }
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(SignedIn.self) private var signedIn: SignedIn?

    var body: some View {
        HStack(alignment: .top, spacing: Space.float) {
            Heading(words).padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading)
            // In an example there is nobody
            if !phone.isExample {
                RoundButton(.person, signedIn?.person.map { "\($0.name), \(W.yourComputer)" } ?? W.yourComputer) { ways.go(.computer) }.floats(in: .circle, answers: true)
            }
        }
        .padding(.horizontal, Space.edge).padding(.top, 8)
    }
}

extension View {
    /// For what stands at a page's foot: no wider than the page's column
    func asWideAsText() -> some View { modifier(AsText()) }
}
private struct AsText: ViewModifier {
    func body(content: Content) -> some View { content.frame(maxWidth: Size.column) }
}

/// Two sentences, either of which may be missing: "Draft 2. Is the meadow clearer now?"
nonisolated func sentences(_ one: String, _ two: String) -> String {
    guard let end = one.last, !two.isEmpty else { return one + two }
    return ".?!…".contains(end) ? "\(one) \(two)" : "\(one). \(two)"
}

/// On which computer the thing is that a page is about, by its id, where there are several
struct There: View {
    let id: String
    init(_ id: String) { self.id = id }
    @Environment(Phone.self) private var phone

    var body: some View {
        let its = phone.whose(id)
        if !its.called.isEmpty { ComputerLine(name: its.called, off: its.off) }
    }
}
struct ComputerLine: View {
    let name: String
    let off: Bool
    var body: some View {
        HStack(spacing: 4) {
            FixedIcon(.computer, 16)
            HStack(spacing: 0) {
                Text(name).lineLimit(1)
                if off { Text(W.andOffline).fixedSize() }
            }
        }
        .type(.small).foregroundStyle(.ink3).accessibilityElement(children: .combine)
    }
}
/// The same in a list, where it has no line of its own: it follows the words that a row has to say. "Draft 3 is ready for you · Studio"
struct SaysWhere: View {
    private let words: String
    private let colour: Color
    private let at: String?
    private let lines: Int?
    /// `at`: the id of what it is about. `lines`: how many the words may take
    init(_ words: String, in colour: Color, at: String?, lines: Int? = nil) { (self.words, self.colour, self.at, self.lines) = (words, colour, at, lines) }
    @Environment(Phone.self) private var phone
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        let place = at.map(phone.place) ?? ""
        if !words.isEmpty || !place.isEmpty {
            // The dot stays with the word before it, so no line begins with one
            let its = Text(words).foregroundStyle(colour), there = Text(words.isEmpty ? place : "\u{A0}· \(place)").foregroundStyle(.ink3)
            (place.isEmpty ? its : Text("\(its)\(there)")).lineLimit(lines.map { text.lines(place.isEmpty ? $0 : $0 + 1) })
        }
    }
}
extension Phone {
    /// On which computer something is, by its id, where there are several: "Studio", "MacBook, offline". When none of them is there the pill says that once
    func place(_ id: String) -> String {
        let its = whose(id)
        return its.called.isEmpty ? "" : its.called + (its.off && computers.contains(where: \.live) ? W.andOffline : "")
    }
    /// The same before other words, for VoiceOver: "Studio. "
    func spoken(_ id: String) -> String {
        let place = place(id)
        return place.isEmpty ? "" : "\(place). "
    }
}

/// While the connection has been away for a while and nothing of this page is kept here: that it will show when a computer answers
struct Unseen: ViewModifier {
    let known: Bool
    var of: Computer?
    @Environment(Phone.self) private var phone

    func body(content: Content) -> some View {
        content.overlay {
            if !known, !Strip.lasts(phone, of).isEmpty {
                Text(W.unseen(of.map(\.called) ?? (phone.computers.count > 1 ? W.oneOfYours : ""))).type(.body).foregroundStyle(.ink2).multilineTextAlignment(.center).padding(Space.edge).allowsHitTesting(false)
            }
        }
    }
}
extension View {
    /// `known`: something of the page has come. `of`: the one computer that it is about, else it is about all
    func unseen(unless known: Bool, of: Computer? = nil) -> some View { modifier(Unseen(known: known, of: of)) }
}
