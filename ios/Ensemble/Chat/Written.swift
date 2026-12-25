import SwiftUI

/// What an agent wrote, its blocks under each other. `chat`: where its pictures lie
struct WrittenText: View {
    let passages: [Passage]
    let chat: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(passages.indices, id: \.self) { i in
                // A heading stands nearer to what is under it
                PassageView(passage: passages[i], chat: chat).equatable().padding(.top, i > 0 && passages[i].isHead ? 12 : 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
private extension Passage {
    var isHead: Bool { if case .head = self { true } else { false } }
}

/// One block of it. It is drawn anew only when it says something else.
struct PassageView: View, Equatable {
    let passage: Passage
    let chat: String

    var body: some View {
        switch passage {
        case .head(let level, let words): Paragraph(words, chat: chat, level < 3 ? .head : .strong).accessibilityAddTraits(.isHeader)
        case .p(let words): Paragraph(words, chat: chat)
        case .plain(let text): Text(verbatim: text).type(.text)
        case .code(let text): Code(text: text)
        case .rule: Color.edge.frame(height: 1).padding(.vertical, 8).accessibilityHidden(true)
        case .quote(let parts):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(parts.indices, id: \.self) { PassageView(passage: parts[$0], chat: chat) }
            }
            .foregroundStyle(.ink2).padding(.leading, Space.inside + 2)
            .overlay(alignment: .leading) { Capsule().fill(.rule).frame(width: 2) }
        case .list(let list): ListOf(list: list, chat: chat)
        case .table(let rows): Table(rows: rows, chat: chat)
        }
    }
}

/// Words with their marks, and the pictures among them
struct Paragraph: View {
    private let words: [Inline]
    private let chat: String
    private let kind: Kind
    @ScaledMetric private var size: CGFloat

    init(_ words: [Inline], chat: String, _ kind: Kind = .text) {
        (self.words, self.chat, self.kind) = (words, chat, kind)
        _size = ScaledMetric(wrappedValue: kind.size, relativeTo: kind.grows)
    }

    var body: some View {
        let pieces = Setting.pieces(words)
        if pieces.count == 1, case .words(let words) = pieces[0] { set(words) } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(pieces.indices, id: \.self) { i in
                    switch pieces[i] {
                    case .words(let words): set(words)
                    case .picture(let path, let says): InText(chat: chat, path: path, words: says)
                    }
                }
            }
        }
    }

    @ViewBuilder private func set(_ words: [Inline]) -> some View {
        let (text, drawn) = Setting(kind: kind, size: size).text(words)
        // Before the SDK of iOS 27 a text that can be selected is never drawn by a renderer. This one is copied from a menu instead, as a whole, which
        // is all that iOS 26 has for the others too
        if drawn {
            text.textRenderer(Inked()).type(kind).tint(.ink).fixedSize(horizontal: false, vertical: true)
                .textSelection(.disabled).contextMenu { Button(W.copy, systemImage: "doc.on.doc") { copy(words.words) } }
        } else { text.type(kind).tint(.ink).fixedSize(horizontal: false, vertical: true) }
    }
}

private struct Code: View {
    let text: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(verbatim: text).font(.code).lineSpacing(4).fixedSize().padding(.horizontal, Space.inside).padding(.vertical, Space.beside)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal).washed(in: .rect(cornerRadius: Radius.cell, style: .continuous)).clipShape(.rect(cornerRadius: Radius.cell, style: .continuous))
    }
}

private struct ListOf: View {
    let list: Listed
    let chat: String
    /// How large its letters are now: its marks stand in the middle of them
    @ScaledMetric(relativeTo: .body) private var size = Kind.text.size

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(list.items.indices, id: \.self) { i in
                let item = list.items[i]
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    mark(i, item.did).frame(width: indent, alignment: .leading)
                    VStack(alignment: .leading, spacing: 8) {
                        let parts = Self.together(item.parts)
                        ForEach(parts.indices, id: \.self) { k in
                            switch parts[k] {
                            case .words(let words), .more(let words): Paragraph(words, chat: chat)
                            case .list(let inner): ListOf(list: inner, chat: chat)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// The same for all its items, with room for the longest number
    private var indent: CGFloat {
        if list.items.contains(where: { $0.did != nil }) { return 28 }
        return list.numbered ? max(24, 6 + CGFloat("\(list.start + list.items.count - 1)".count) * size * 0.58) : 24
    }

    @ViewBuilder private func mark(_ i: Int, _ did: Bool?) -> some View {
        if did == nil, list.numbered { Text(verbatim: "\(list.start + i)").type(.text).foregroundStyle(.ink3).fixedSize().padding(.leading, 2) } else {
            Group {
                switch did {
                case true?: FixedIcon(.check, 20).foregroundStyle(.done)
                case false?: Circle().strokeBorder(.rule, lineWidth: 1.5).frame(width: 14, height: 14).padding(.leading, 3)
                case nil: Circle().fill(.rule).frame(width: 5, height: 5).padding(.leading, 6)
                }
            }
            .alignmentGuide(.firstTextBaseline) { [size] in $0[VerticalAlignment.center] + size * 0.26 }
            .accessibilityElement().accessibilityLabel(did.map { $0 ? W.stepDone : W.stepNotFinished } ?? "").accessibilityHidden(did == nil)
        }
    }

    // The lines of an item run on in one paragraph, up to a list in it
    private static func together(_ parts: [Listed.Item.Part]) -> [Listed.Item.Part] {
        var out: [Listed.Item.Part] = []
        for part in parts {
            if case .more(let more) = part, case .words(let had)? = out.last { out[out.count - 1] = .words(had + [.text(" ")] + more) }
            else if case .more(let more) = part { out.append(.words(more)) }
            else { out.append(part) }
        }
        return out
    }
}

/// A table is as wide as its words need, up to the room there is; more than fits scrolls sideways
private struct Table: View {
    let rows: [[[Inline]]]
    let chat: String
    @State private var room: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var size = Kind.small.size

    var body: some View {
        let columns = rows.map(\.count).max() ?? 0
        ScrollView(.horizontal, showsIndicators: false) {
            Columns(count: columns, room: room, gap: Space.inside) {
                ForEach(rows.indices, id: \.self) { r in
                    ForEach(0..<columns, id: \.self) { c in
                        let words = c < rows[r].count ? rows[r][c] : [], hasPicture = Setting.pieces(words).contains { if case .picture = $0 { true } else { false } }
                        Paragraph(r == 0 ? [.strong(words)] : words, chat: chat, .small).padding(.vertical, 8)
                            .layoutValue(key: Cell.self, value: hasPicture ? nil : Cell(words: words, isHead: r == 0, size: size))
                    }
                    Color.edge.frame(height: 1).accessibilityHidden(true)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
    }
}

/// What a cell says: while it says the same it isn't measured again, however many rows come under it. A picture has none, since it grows when it is there
nonisolated private struct Cell: LayoutValueKey, Equatable, Sendable {
    static let defaultValue: Cell? = nil
    let words: [Inline]
    let isHead: Bool
    let size: CGFloat
}

/// `count` cells and the line under them, row after row. A column is as wide as its widest cell; when that is more than there is room for, each gives
/// what it can of it, down to a few words.
nonisolated private struct Columns: Layout {
    let count: Int
    let room: CGFloat
    let gap: CGFloat
    private static let least: CGFloat = 76

    struct Measured { let its: Cell, width: CGFloat; var at: CGFloat = -1, height: CGFloat = 0 }
    struct Laid { var widths: [CGFloat] = [], heights: [CGFloat] = [], of: CGFloat = -1, cells: [Int: Measured] = [:] }
    func makeCache(subviews: Subviews) -> Laid { Laid() }
    func updateCache(_ cache: inout Laid, subviews: Subviews) { cache.of = -1 }

    private func width(_ i: Int, _ all: Subviews, _ cache: inout Laid) -> CGFloat {
        let its = all[i][Cell.self]
        if let its, let had = cache.cells[i], had.its == its { return had.width }
        let width = all[i].sizeThatFits(.unspecified).width.rounded(.up)
        cache.cells[i] = its.map { Measured(its: $0, width: width) }
        return width
    }
    private func height(_ i: Int, _ width: CGFloat, _ all: Subviews, _ cache: inout Laid) -> CGFloat {
        if let had = cache.cells[i], had.at == width { return had.height }
        let height = all[i].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        cache.cells[i]?.at = width
        cache.cells[i]?.height = height
        return height
    }

    private func lay(_ all: Subviews, _ cache: inout Laid) {
        if cache.of == room { return }
        let row = count + 1, rows = all.count / row
        let most = (0..<count).map { c in (0..<rows).map { width($0 * row + c, all, &cache) }.max() ?? 0 }
        let free = room - gap * CGFloat(count)
        var widths = most
        if most.reduce(0, +) > free {
            let least = most.map { min($0, Self.least) }
            let (low, high) = (least.reduce(0, +), most.reduce(0, +))
            let share = high > low ? max(0, min(1, (free - low) / (high - low))) : 0
            widths = zip(least, most).map { $0 + ($1 - $0) * share }
        }
        cache.heights = (0..<rows).map { r in (0..<count).map { height(r * row + $0, widths[$0], all, &cache) }.max() ?? 0 }
        (cache.widths, cache.of) = (widths, room)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Laid) -> CGSize {
        lay(subviews, &cache)
        return CGSize(width: cache.widths.reduce(0) { $0 + $1 + gap }, height: cache.heights.reduce(0) { $0 + $1 + 1 })
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Laid) {
        lay(subviews, &cache)
        var y = bounds.minY
        for (r, height) in cache.heights.enumerated() {
            var x = bounds.minX
            for (c, width) in cache.widths.enumerated() {
                subviews[r * (count + 1) + c].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: width, height: height))
                x += width + gap
            }
            subviews[r * (count + 1) + count].place(at: CGPoint(x: bounds.minX, y: y + height), proposal: ProposedViewSize(width: bounds.width, height: 1))
            y += height + 1
        }
    }
}
