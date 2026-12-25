import SwiftUI

/// Sets the words of a paragraph, a heading or a cell: `Setting(kind: .text, size: size).text(words)`. `size`: how large its letters are, with the
/// phone's text size now
struct Setting {
    let kind: Kind
    let size: CGFloat

    enum Piece { case words([Inline]), picture(String, String) }

    /// A picture in a text stands under what comes before it
    static func pieces(_ words: [Inline]) -> [Piece] {
        var out: [Piece] = []
        func put(_ x: Inline) {
            if case .words(let had)? = out.last { out[out.count - 1] = .words(had + [x]) } else { out.append(.words([x])) }
        }
        func inside(_ of: [Inline], _ again: ([Inline]) -> Inline) {
            for piece in pieces(of) {
                switch piece {
                case .words(let w): put(again(w))
                case .picture: out.append(piece)
                }
            }
        }
        for x in words {
            switch x {
            case .picture(let path, let says): out.append(.picture(path, says))
            case .strong(let w): inside(w, Inline.strong)
            case .em(let w): inside(w, Inline.em)
            case .struck(let w): inside(w, Inline.struck)
            default: put(x)
            }
        }
        return out
    }

    /// `drawn`: something in it that a `Text` has no way to show, so `Inked` draws it
    func text(_ words: [Inline]) -> (text: Text, drawn: Bool) {
        var line = Line()
        add(words, Style(), &line)
        line.end()
        return (Self.joined(line.parts[...]), line.drawn)
    }

    private struct Style { var strong = false, em = false, struck = false }

    private struct Line {
        var parts: [Text] = []
        var plain = AttributedString()
        var drawn = false
        mutating func end() {
            if !plain.characters.isEmpty { parts.append(Text(plain)) }
            plain = AttributedString()
        }
    }

    private func add(_ words: [Inline], _ style: Style, _ line: inout Line) {
        for x in words {
            switch x {
            case .text(let t), .name(let t): put(t, style, &line)
            case .newLine: put("\n", style, &line)
            case .picture(_, let says): put(says, style, &line)
            case .link(let to, let says, let named): put(says, style, &line, link: named ? Leaves.asked(to.url) : to.url)
            case .strong(let w): add(w, with(style) { $0.strong = true }, &line)
            case .em(let w): add(w, with(style) { $0.em = true }, &line)
            case .struck(let w): add(w, with(style) { $0.struck = true }, &line)
            case .code(let c):
                // The chip has a little room at its sides, which no letter stands for: what is copied is what was written
                let room = size * 0.3
                if let last = line.plain.characters.indices.last { line.plain[last..<line.plain.endIndex].kern = room }
                line.end()
                var its = AttributedString(c)
                its.font = .system(size: size * 0.875, weight: style.strong ? .medium : .regular, design: .monospaced)
                if let last = its.characters.indices.last { its[last..<its.endIndex].kern = room }
                line.parts.append(Text(its).customAttribute(InChip(room: room)))
                line.drawn = true
            }
        }
    }

    private func with(_ style: Style, _ change: (inout Style) -> Void) -> Style {
        var style = style
        change(&style)
        return style
    }

    private func put(_ t: String, _ style: Style, _ line: inout Line, link: URL? = nil) {
        var its = AttributedString(t)
        if style.strong, kind.face != .title { its.font = .custom(Face.medium.rawValue, size: kind.size, relativeTo: kind.grows) }
        if style.struck { its.strikethroughStyle = .single }
        if let link {
            its.link = link
            its.foregroundColor = .ink
            its.underlineStyle = Text.LineStyle(color: .rule)
        }
        guard style.em else { return line.plain += its }
        line.end()
        line.parts.append(Text(its).customAttribute(Leans()))
        line.drawn = true
    }

    // Two and two, so that a text of many parts doesn't stand in itself a hundred deep
    private static func joined(_ parts: ArraySlice<Text>) -> Text {
        if parts.count < 2 { return parts.first ?? Text(verbatim: "") }
        let middle = parts.startIndex + parts.count / 2
        return Text("\(joined(parts[..<middle]))\(joined(parts[middle...]))")
    }
}

nonisolated private struct InChip: TextAttribute { let room: CGFloat }
nonisolated private struct Leans: TextAttribute {}

/// Draws what a `Text` can't: the ground under code, and the leaning letters that Commissioner hasn't got, leaned by the browser's 14 degrees
nonisolated struct Inked: TextRenderer {
    var displayPadding: EdgeInsets { EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8) }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        for line in layout {
            var chip: (rect: CGRect, room: CGFloat)?
            nonisolated func close() {
                guard let its = chip else { return }
                let rect = CGRect(x: its.rect.minX - its.room, y: its.rect.minY - 1, width: its.rect.width + its.room, height: its.rect.height + 2)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 6, style: .continuous), with: .color(.wash))
                chip = nil
            }
            for run in line {
                if let its = run[InChip.self] { chip = (chip?.rect.union(run.typographicBounds.rect) ?? run.typographicBounds.rect, its.room) } else { close() }
            }
            close()
            for run in line {
                guard run[Leans.self] != nil else {
                    ctx.draw(run)
                    continue
                }
                var leaned = ctx
                leaned.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.249, d: 1, tx: 0.249 * run.typographicBounds.origin.y, ty: 0))
                leaned.draw(run)
            }
        }
    }
}
