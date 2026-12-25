import SwiftUI

/// One line of the conversation. Text that grows changes its line alone, so this is all that is drawn again.
struct TalkRow: View {
    let line: Line
    let chat: String
    let texts: Texts
    let draft: Draft

    var body: some View {
        switch line.item {
        case .person(let x): Mine(said: x, chat: chat)
        case .agent(let x): WrittenText(passages: texts.passages(x.id, x.text), chat: chat).foregroundStyle(.ink).textSelection(.enabled)
        case .notice(let x): NoticeRow(words: x.text)
        case .work(let x): WorkRow(work: x)
        case .shown(let x): ShownThing(shown: x, chat: chat, opensStep: true)
        case .question(let q): asked(q, may: false)
        case .permission(let q): asked(q, may: true)
        default: EmptyView()
        }
    }

    // Once it has its answer it is a part of the conversation like any other: what the agent asked, and what the person said
    @ViewBuilder private func asked(_ q: Question, may: Bool) -> some View {
        if let answered = q.answered, !answered.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                Text(q.words).type(.text).foregroundStyle(.ink).textSelection(.enabled)
                ToTheRight { Bubble(words: answered) }
            }
        } else { Asking(q, chat: chat, may: may) { draft.sent += 1 } }
    }
}

/// What the person said, at the right, and over it what they sent along
private struct Mine: View {
    let said: Said
    let chat: String

    var body: some View {
        let pictures = said.files.filter(Kinds.isPicture), rest = said.files.filter { !Kinds.isPicture($0) }
        VStack(alignment: .trailing, spacing: 8) {
            if !pictures.isEmpty { Album(chat: chat, paths: pictures, sent: true) }
            ForEach(rest.indices, id: \.self) { i in ToTheRight { Bubble(words: rest[i].split { $0 == "/" || $0 == "\\" }.last.map(String.init) ?? rest[i], icon: .page) } }
            if !said.text.isEmpty { ToTheRight { Bubble(words: said.text) } }
        }
        .frame(maxWidth: .infinity, alignment: .trailing).accessibilityElement(children: .contain)
    }
}

/// The person's words on their tint. `icon`: it is a file's name
struct Bubble: View {
    let words: String
    var icon: AppIcon.Name?

    var body: some View {
        HStack(spacing: 8) {
            if let icon { FixedIcon(icon, Size.inButton).foregroundStyle(.ink3) }
            Text(verbatim: words).type(.body).foregroundStyle(.ink).textSelection(.enabled)
        }
        .padding(.horizontal, 18).padding(.vertical, 12).washed(in: .rect(cornerRadius: 22, style: .continuous))
    }
}

/// As wide as its words, up to most of the room, and at its right end
nonisolated struct ToTheRight: Layout {
    private static let share: CGFloat = 0.86
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width, width.isFinite else { return subviews.first?.sizeThatFits(.unspecified) ?? .zero }
        return CGSize(width: width, height: subviews.first?.sizeThatFits(ProposedViewSize(width: width * Self.share, height: nil)).height ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing, proposal: ProposedViewSize(width: bounds.width * Self.share, height: nil))
    }
}

/// What the computer has to say in between
struct NoticeRow: View {
    let words: String
    var body: some View { Text(words).type(.small).foregroundStyle(.ink3).frame(maxWidth: .infinity, alignment: .leading) }
}

/// What the agent did, folded
private struct WorkRow: View {
    let work: Work
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(still ? nil : .settle) { open.toggle() } } label: {
                HStack(spacing: 4) {
                    Text(words)
                    if !work.steps.isEmpty { FixedIcon(.right, 16).rotationEffect(.degrees(open ? 90 : 0)) }
                }
                .type(.small).frame(minHeight: Size.touch).contentShape(.rect)
            }
            // A finger has its room, and the lines stand as close as any others; the largest letters are as high as that by themselves
            .buttonStyle(.plain).padding(.vertical, text.isAccessibilitySize ? 0 : -12).accessibilityValue(open ? work.steps.joined(separator: ". ") : "").allowsHitTesting(!work.steps.isEmpty)
            if open {
                VStack(alignment: .leading, spacing: 4) { ForEach(work.steps.indices, id: \.self) { Text(work.steps[$0]).type(.small) } }.padding(.top, 14).transition(.opacity)
            }
        }
        .foregroundStyle(.ink3).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var words: String {
        guard let s = work.seconds, s >= 1 else { return W.worked }
        let minutes = W.minutes(s)
        return W.workedFor(minutes.isEmpty ? "\(Int(s)) s" : minutes)
    }
}
