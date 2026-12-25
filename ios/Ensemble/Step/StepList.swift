import SwiftUI

/// Every step, for a sheet
struct StepList: View {
    let title: String
    let chat: String
    let flow: Flow
    let status: Status
    let open: (String) -> Void

    var body: some View { SheetPage(title) { StepRows(chat: chat, flow: flow, status: status, open: open).padding(.top, 4) } }
}

/// The steps in order. Where the person comes in, and what is in work, stands out; what agents do between is one line. Those that are done are folded, so
/// it begins where the work is. A step that has drafts opens (`open` gets its id). Without a `chat` it is a workflow that isn't running.
struct StepRows: View {
    let chat: String
    let flow: Flow
    let status: Status
    let open: (String) -> Void
    /// Those that are done are shown too
    @State private var all = false
    @Environment(\.accessibilityReduceMotion) private var still

    /// More than so many done at the beginning are one line
    private static let few = 5

    var body: some View {
        let frames = Frames(flow, status), lines = frames.list, begun = frames.chip?.tone != .fresh
        let done = chat.isEmpty || all ? 0 : lines.prefix { [.made, .passed, .skipped].contains($0.kind) }.count, folded = done > Self.few ? done : 0
        VStack(alignment: .leading, spacing: 0) {
            if folded > 0 {
                Button { withAnimation(still ? nil : .settle) { all = true } } label: {
                    Marked(StepMark(lines[folded - 1]), .body) { Text("\(W.stepsDone(folded)) \(Text(W.show).underline(color: .rule))").type(.body).foregroundStyle(.ink2) }
                        .padding(.vertical, 6).frame(minHeight: Size.touch)
                }
                .buttonStyle(RowButton())
            }
            ForEach(Part.all(lines.dropFirst(folded), begun: begun)) { part in
                if part.alone {
                    let step = part.lines[0].step
                    StepRow(chat: chat, line: part.lines[0], begun: begun, clips: step.pieces.isEmpty ? [] : frames.entry(step).pictures.compactMap { $0 }, open: open)
                } else { Stretch(lines: part.lines) }
            }
        }
    }
}

/// A step that stands alone, or some that agents do one after the other
nonisolated private struct Part: Identifiable {
    var lines: [StepLine]
    let alone: Bool
    var id: String { lines[0].id }

    static func all(_ lines: ArraySlice<StepLine>, begun: Bool) -> [Part] {
        var out: [Part] = []
        for line in lines {
            let alone = line.step.human != nil || ![.made, .skipped, .later].contains(line.kind) || (line.at && begun)
            if !alone, let last = out.last, !last.alone, last.lines[0].kind == line.kind { out[out.count - 1].lines.append(line) } else { out.append(Part(lines: [line], alone: alone)) }
        }
        return out
    }
}

private struct Stretch: View {
    let lines: [StepLine]

    var body: some View {
        let kind = lines[0].kind, names = lines.map(\.step.label).joined(separator: ", ")
        Marked(StepMark(lines[0]), .body) {
            VStack(alignment: .leading, spacing: 0) {
                Text(names).type(.body).foregroundStyle(.ink2)
                if kind == .skipped { Text(W.skipped).type(.small).foregroundStyle(.ink3) }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine).accessibilityLabel(kind == .made ? "\(names). \(W.stepDone)" : kind == .skipped ? "\(names). \(W.skipped)" : names)
    }
}

private struct StepRow: View {
    let chat: String
    let line: StepLine
    let begun: Bool
    /// The pictures of its pieces
    let clips: [String]
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if line.opens, !chat.isEmpty { Button { open(line.id) } label: { face }.buttonStyle(RowButton()) } else { face }
            if !clips.isEmpty { Clips(chat: chat, paths: clips) }
        }
    }

    private var face: some View {
        Marked(StepMark(line), .head) {
            VStack(alignment: .leading, spacing: 0) {
                Text(line.step.label).type(.head).foregroundStyle(.ink)
                if !words.isEmpty { Text(words).type(.small).foregroundStyle(ink) }
            }
        }
        .padding(.vertical, 8).accessibilityElement(children: .combine)
    }

    private var words: String {
        let step = line.step
        switch line.kind {
        case .made, .passed: return step.passed.map { W.notAsked($0.why) } ?? (step.round?.you?.did == "approved" ? W.youApproved : W.stepDone)
        case .yours: return step.status == .waiting && step.round?.you == nil ? W.ready(step.whatWaits) : line.says
        case .now: return step.pieces.isEmpty ? line.says : W.ofMany(step.pieces.count { $0.over }, step.pieces.count)
        // Where the person comes in is said by the ring, and what they do there when it isn't to approve
        case .gate, .later: return line.at && begun ? line.says : step.human == .approve ? "" : step.humanWords
        case .broke, .held, .unsure, .skipped: return line.says
        }
    }
    private var ink: Color {
        switch line.kind {
        case .yours: .youInk
        case .now: .work
        case .broke: .fail
        default: .ink2
        }
    }
}

/// Words with a step's mark before them, in the middle of their first line, whatever the person's text size
private struct Marked<Words: View>: View {
    private let mark: StepMark
    private let kind: Kind
    private let words: Words
    init(_ mark: StepMark, _ kind: Kind, @ViewBuilder words: () -> Words) { (self.mark, self.kind, self.words) = (mark, kind, words()) }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(verbatim: " ").type(kind).hidden().frame(width: 14).overlay { mark }
            words.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Space.edge)
    }
}
/// What a step has made so far, each to be seen whole
private struct Clips: View {
    let chat: String
    let paths: [String]
    @State private var at = 0
    @State private var full = false
    @Namespace private var space

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 6) {
                ForEach(paths.indices, id: \.self) { i in
                    Button { (at, full) = (i, true) } label: { Thumb(chat: chat, path: paths[i]) }
                        .buttonStyle(CardButton()).grows("\(i)", in: space).accessibilityLabel(W.ofMany(i + 1, paths.count))
                }
            }
            .frame(height: Size.thumb.height)
        }
        .scrollIndicators(.hidden).contentMargins(.leading, Space.edge + 28, for: .scrollContent).contentMargins(.trailing, Space.edge, for: .scrollContent)
        .padding(.top, 8).padding(.bottom, 6)
        .cover($full, from: "\(at)", in: space) { PicturesFull(chat: chat, paths: paths, at: $at) { full = false } }
    }
}

/// Beside each other as long as there is room, then on the next line
nonisolated struct Wrapped: Layout {
    var gap: CGFloat
    var lines: CGFloat = 0
    var centred = false

    private func places(_ all: Subviews, _ width: CGFloat) -> (size: CGSize, at: [CGRect]) {
        var rows: [[(Int, CGSize)]] = [[]]
        var x: CGFloat = 0
        for (i, view) in all.enumerated() {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { (rows, x) = (rows + [[]], 0) }
            rows[rows.count - 1].append((i, size))
            x += size.width + gap
        }
        var out = Array(repeating: CGRect.zero, count: all.count)
        var y: CGFloat = 0, widest: CGFloat = 0
        for row in rows {
            let height = row.map(\.1.height).max() ?? 0
            var x: CGFloat = 0
            for (i, size) in row {
                out[i] = CGRect(origin: CGPoint(x: x, y: y + (height - size.height) / 2), size: size)
                x += size.width + gap
            }
            widest = max(widest, x - gap)
            y += height + lines
        }
        return (CGSize(width: max(0, widest), height: max(0, y - lines)), out)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { places(subviews, proposal.width ?? .infinity).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (_, all) = places(subviews, bounds.width)
        for (view, at) in zip(subviews, all) {
            let right = centred ? all.filter { $0.minY <= at.midY && $0.maxY >= at.midY }.map(\.maxX).max() ?? 0 : bounds.width
            view.place(at: CGPoint(x: bounds.minX + (bounds.width - right) / 2 + at.minX, y: bounds.minY + at.minY), proposal: ProposedViewSize(at.size))
        }
    }
}
