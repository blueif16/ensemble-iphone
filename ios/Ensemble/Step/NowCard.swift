import SwiftUI

/// The pill over a chat's box: whose work it is (`head`, the agent in its ring), how it stands, in blue while an agent is at it and in green once it is
/// done, in small what is to do or who comes next, and the one thing to press (`acts`). `open`: a press on the rest shows every step, and where there is
/// nothing else to press an arrow says so. An answer falls into it.
struct NowCard<Head: View, Acts: View>: View {
    private let status: Status
    private let open: (() -> Void)?
    private let head: Head
    private let acts: Acts
    @Environment(\.dynamicTypeSize) private var text

    init(_ status: Status, open: (() -> Void)? = nil, @ViewBuilder head: () -> Head = { EmptyView() }, @ViewBuilder acts: () -> Acts = { EmptyView() }) {
        (self.status, self.open, self.head, self.acts) = (status, open, head(), acts())
    }

    var body: some View {
        // With the largest letters the button goes under the words
        let beside = text.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.card)) : AnyLayout(HStackLayout(spacing: 10))
        beside {
            if let open { Button(action: open) { says }.buttonStyle(.plain).accessibilityHint(W.allSteps) } else { says }
            acts
        }
        .padding(.leading, 11).padding([.trailing, .vertical], 9).frame(minHeight: Size.pill)
        .floats(in: .rect(cornerRadius: Size.pill / 2, style: .continuous), answers: true).barLetters()
        .catches()
    }

    private var says: some View {
        HStack(spacing: 10) {
            head
            VStack(alignment: .leading, spacing: -4) {
                Text(status.title).type(.strong).foregroundStyle(ink).lineLimit(2)
                if !status.line.isEmpty { Text(status.line).type(.small).foregroundStyle(.ink2).lineLimit(text.isAccessibilitySize ? 2 : 1) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if open != nil, Acts.self == EmptyView.self { FixedIcon(.back, 20).rotationEffect(.degrees(90)).foregroundStyle(.ink3).padding(.trailing, 8) }
        }
        .contentShape(.rect).accessibilityElement(children: .combine)
    }

    private var ink: Color {
        switch status.tone {
        case .work where status.chip?.tone != .held: .work
        case .over: .done
        default: .ink
        }
    }
}
