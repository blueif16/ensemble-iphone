import SwiftUI

// What the pages are made of: a row, a line of the pages about the person, the headings over them, an agent's mark in its ring, a small picture, an answer
// to pick, the pill that says what goes on, and what a page says when it has nothing to show.

/// A row, from edge to edge: what it is, and under it in small what there is to say, in the colour that says how it stands. `lead` is before the words,
/// `tail` after them: `Button { … } label: { ListRow(chat.title, says, in: .youInk) { AgentRing(chat) } }.buttonStyle(RowButton())`. `at`: the id of what
/// it is, and after its words stands on which computer that is, where there are several
struct ListRow<Lead: View, Tail: View>: View {
    private let title: String
    private let words: String?
    private let colour: Color
    private let strong: Bool
    private let lines: Int
    private let at: String?
    private let lead: Lead
    private let tail: Tail
    @Environment(\.dynamicTypeSize) private var text

    /// `strong`: its name counts, as in the Inbox. `lines`: how many the words may take
    init(_ title: String, _ words: String? = nil, in colour: Color = .ink2, strong: Bool = false, lines: Int = 1, at: String? = nil,
         @ViewBuilder lead: () -> Lead = { EmptyView() }, @ViewBuilder tail: () -> Tail = { EmptyView() }) {
        (self.title, self.words, self.colour, self.strong, self.lines, self.at, self.lead, self.tail) = (title, words, colour, strong, lines, at, lead(), tail())
    }

    var body: some View {
        // With the largest letters what is after the words goes under them
        let beside = text.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.card)) : AnyLayout(HStackLayout(spacing: Space.beside))
        HStack(spacing: Space.beside) {
            lead
            beside {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).type(strong ? .strong : .body).foregroundStyle(.ink).lineLimit(text.lines(2))
                    SaysWhere(words ?? "", in: colour, at: at, lines: lines).type(.small)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                tail
            }
        }
        .padding(.horizontal, Space.edge).padding(.vertical, 10).frame(minHeight: 64)
    }
}

/// A line of the pages about the person and their computers: what it is, how it stands at its end or an icon that says what a press does, and under its
/// name in small what it means. From edge to edge, as every row: `Button { … } label: { ItemRow(W.keepFor, value: W.days(7)) }.buttonStyle(RowButton())`.
/// `turned`: how far the icon is, in degrees. `danger`: it takes something away. `busy`: what was pressed is under way
struct ItemRow: View {
    private let name: String
    private let about: String?
    private let value: String?
    private let colour: Color
    private let icon: AppIcon.Name?
    private let turned: Double
    private let danger: Bool
    private let busy: Bool
    @Environment(\.isEnabled) private var enabled

    init(_ name: String, about: String? = nil, value: String? = nil, in colour: Color = .ink2, icon: AppIcon.Name? = nil, turned: Double = 0, danger: Bool = false, busy: Bool = false) {
        (self.name, self.about, self.value, self.colour, self.icon, self.turned, self.danger, self.busy) = (name, about, value, colour, icon, turned, danger, busy)
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if let value { withValue(value) } else { called }
                if let about, !about.isEmpty { Text(about).type(.small).foregroundStyle(.ink2) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if busy { ProgressView().controlSize(.small).padding(.leading, Space.inside) }
            if let icon {
                FixedIcon(icon, 20).rotationEffect(.degrees(turned)).foregroundStyle(.ink3).padding(.leading, value == nil ? Space.inside : 8)
            }
        }
        .padding(.horizontal, Space.edge).padding(.vertical, 8).frame(minHeight: 56)
        .accessibilityElement(children: .combine)
    }

    private var called: some View { Text(name).type(.body).foregroundStyle(!enabled ? Color.ink3 : danger ? .fail : .ink) }

    // Beside its name as long as both are whole in one line, else under it
    private func withValue(_ value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                called.lineLimit(1)
                Spacer(minLength: Space.inside)
                Text(value).type(.body).foregroundStyle(colour).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 0) {
                called
                Text(value).type(.small).foregroundStyle(colour)
            }
        }
    }
}

/// The name of some rows: a day, "Pinned"
struct GroupHead: View {
    let words: String
    init(_ words: String) { self.words = words }
    var body: some View {
        Heading(words, .head).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.edge).padding(.top, 24).padding(.bottom, 6)
    }
}

/// The name of a part of the pages about the person: `PartHead(W.thisPhone)`
struct PartHead: View {
    let words: String
    init(_ words: String) { self.words = words }
    var body: some View {
        Heading(words, .head).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.edge).padding(.top, 28).padding(.bottom, 4)
    }
}

/// One of the facts that open under such a line: "System  macOS 26.2"
struct FactLine: View {
    let name, words: String
    @ScaledMetric(relativeTo: .body) private var room: CGFloat = 88
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        let large = text.isAccessibilitySize
        let beside = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        beside {
            Text(name).type(.small).foregroundStyle(.ink3).frame(minWidth: large ? 0 : room, alignment: .leading)
            Text(words).type(.small).foregroundStyle(.ink2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// What a page says in place of what it has not
struct Nothing: View {
    let words: String
    init(_ words: String) { self.words = words }
    var body: some View {
        Text(words).type(.title).foregroundStyle(.ink2).padding(Space.edge).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An agent's logo, and round it how far its workflow is, in the colour that says how it stands: `AgentRing(chat)`
struct AgentRing: View {
    private let agent: String
    private let tone: Status.Tone?
    private let share: Double?
    init(_ agent: String, _ tone: Status.Tone?, share: Double?) { (self.agent, self.tone, self.share) = (agent, tone, share) }
    init(_ chat: Chat) { self.init(chat.agent, chat.stands?.tone, share: chat.workflow?.share) }

    var body: some View {
        ZStack {
            if let tone, let share {
                Circle().stroke(.edge, lineWidth: 2.5).padding(2.5)
                Circle().trim(from: 0, to: max(0.02, share)).stroke(tone.ring, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90)).padding(2.5)
            }
            Logo(agent).foregroundStyle(tone == nil ? Color.ink3 : .ink)
        }
        .frame(width: Size.ring, height: Size.ring).accessibilityHidden(true)
    }
}
/// In an agent's place: the computer is off
struct OffMark: View {
    var body: some View { FixedIcon(.computer).foregroundStyle(.ink3).frame(width: Size.ring, height: Size.ring) }
}

nonisolated extension Status.Tone {
    /// The colour of its ring
    var ring: Color {
        switch self {
        case .turn: .you
        case .work: .work
        case .over: .done
        case .stop, .bad: .rule
        }
    }
    /// The colour of the words that say it
    var ink: Color {
        switch self {
        case .turn: .youInk
        case .work: .work
        case .over: .done
        case .stop: .ink2
        case .bad: .fail
        }
    }
}

/// A picture at a row's end: `Thumb(chat: id, path: path)`
struct Thumb: View {
    let chat: String
    let path: String
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous)
        Picture(chat: chat, path: path).frame(width: Size.thumb.width, height: Size.thumb.height).background(.wash).clipShape(shape)
            .overlay { shape.strokeBorder(.edge, lineWidth: 1) }.accessibilityHidden(true)
    }
}

/// One of the answers to a question: `Button { … } label: { AnswerRow(choice.label, about: choice.about, picked: on) }.buttonStyle(CardButton())`
struct AnswerRow: View {
    let words: String
    let about: String?
    let picked: Bool
    init(_ words: String, about: String? = nil, picked: Bool) { (self.words, self.about, self.picked) = (words, about, picked) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.picture, style: .continuous)
        HStack(spacing: Space.beside) {
            VStack(alignment: .leading, spacing: 0) {
                Text(words).type(.body).foregroundStyle(.ink)
                if let about, !about.isEmpty { Text(about).type(.small).foregroundStyle(.ink2) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            FixedIcon(.check).foregroundStyle(.youInk).opacity(picked ? 1 : 0)
        }
        .padding(.horizontal, 20).padding(.vertical, 12).frame(minHeight: 56).washed(in: shape)
        .overlay { if picked { shape.strokeBorder(.youInk, lineWidth: 2) } }.contentShape(shape)
        .accessibilityElement(children: .combine).accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// The pill that says what goes on: whose work it is, its name, and in small what is done now. It floats: `.floats(in: …)` is in it.
/// `GoesOn(chat.title, st.title, in: .work) { AgentRing(chat) } tail: { Button(W.stop) … }`
struct GoesOn<Lead: View, Tail: View>: View {
    private let title: String
    private let words: String
    private let colour: Color
    private let lines: Int
    private let floats: Bool
    private let lead: Lead
    private let tail: Tail
    @Environment(\.dynamicTypeSize) private var text
    /// `lines`: how many the words may take, where they have to be read whole. `floats`: false where it stands in something that floats
    init(_ title: String, _ words: String, in colour: Color, lines: Int = 1, floats: Bool = true, @ViewBuilder lead: () -> Lead, @ViewBuilder tail: () -> Tail = { EmptyView() }) {
        (self.title, self.words, self.colour, self.lines, self.floats, self.lead, self.tail) = (title, words, colour, lines, floats, lead(), tail())
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Size.pill / 2, style: .continuous)
        if floats { row.contentShape(shape).floats(in: shape, answers: true).barLetters() } else { row.contentShape(shape) }
    }

    private var row: some View {
        let lines = text.isAccessibilitySize ? max(2, lines) : lines
        return HStack(spacing: 10) {
            lead
            VStack(alignment: .leading, spacing: -4) {
                Text(title).type(.strong).foregroundStyle(.ink).lineLimit(lines)
                if !words.isEmpty { Text(words).type(.small).foregroundStyle(colour).lineLimit(lines).contentTransition(.opacity) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            tail
        }
        .padding(.leading, 11).padding([.trailing, .vertical], 9).frame(minHeight: Size.pill)
    }
}
