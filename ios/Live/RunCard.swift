import SwiftUI

/// What an agent does, on the lock screen. While it works that is a leaf of the app's paper: its name, what it does, how far it is. At the moment it becomes the
/// person's turn it is the Inbox, so it has the Inbox's sky and its heron: from two metres one sees which of the two it is.
struct RunCard: View {
    let shown: RunShown
    /// StandBy shows it alone and large, on the black that goes over into the phone's edge
    var isAlone = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.isLuminanceReduced) private var isDim

    var body: some View {
        Under160 {
            // First what it does gets less room, then its name
            ViewThatFits(in: .vertical) {
                if shown.tone == .turn {
                    turn(lines: nil)
                    turn(lines: 3)
                    turn(lines: 2)
                } else {
                    work(title: 2, now: 2)
                    work(title: 2, now: 1)
                    work(title: 1, now: 1)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .background { ground }
        .animation(isDim ? nil : still ? .ease : .settle, value: shown)
    }

    // ---------- at work, done, stopped, or not heard of ----------

    private func work(title: Int, now: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: shown.stands == nil ? .center : .top, spacing: 12) {
                Text(shown.title).typed(.head).foregroundStyle(.ink).lineLimit(title).frame(maxWidth: .infinity, alignment: .leading)
                LiveMark().foregroundStyle(.ink2)
            }
            if let words = shown.now { Text(words).typed(.small).foregroundStyle(.ink2).lineLimit(now).contentTransition(.opacity) }
            if let share = shown.share { RunPieces(share: share).padding(.top, 10).padding(.bottom, 7) }
            if let stands = shown.stands {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(stands).typed(.small, .medium).foregroundStyle(colour).lineLimit(shown.share == nil ? now : 1).monospacedDigit().contentTransition(.numericText())
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Group { if let since = shown.since { RunTime(since: since) } else if let took = shown.took { Text(took).lineLimit(1) } }
                        .typed(.small).foregroundStyle(.ink2).multilineTextAlignment(.trailing).layoutPriority(1)
                }
                .padding(.top, 2)
            }
        }
        .padding(14).frame(minHeight: 84).accessibilityElement(children: .combine)
    }

    private var colour: Color {
        switch shown.tone {
        case .work, .turn: .work
        case .over: .done
        case .bad: .fail
        case .still: .ink2
        }
    }

    // ---------- the person's turn ----------

    /// `lines`: none as long as all of it can be read, in lines of about the same length
    private func turn(lines: Int?) -> some View {
        let asked = Text(shown.now ?? W.yourTurn).typed(.head)
        return VStack(alignment: .leading, spacing: 2) {
            Text(shown.title).typed(.small).lineLimit(1)
            if let lines { asked.lineLimit(lines) } else { Balanced { asked } }
            if let stands = shown.stands { Text(stands).typed(.small).lineLimit(1) }
        }
        .foregroundStyle(.ink).padding([.vertical, .leading], 14).padding(.trailing, 104).frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .overlay(alignment: .bottomTrailing) {
            LiveHeron(isAlone ? .night : .asks, 84).padding(.trailing, 18).padding(.bottom, 12).transition(comes)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(shown.says)
    }

    // It comes down and stands
    private var comes: AnyTransition { still ? .opacity : .offset(x: 26, y: -46).combined(with: .opacity).animation(.rise) }

    // It is drawn here and not left to iOS, which takes one colour alone
    @ViewBuilder private var ground: some View {
        if isAlone { Color.black } else if shown.tone == .turn {
            // The cloud's right hump stands under the bird
            LiveSky(clouds: [.init(name: "crest", wide: 1.62, out: 0.62, top: 20)]).transition(.opacity)
        } else { Color.paper }
    }
}

/// iOS cuts a card off at 160 points. What is in it is told so, and the card is as high as it needs to be.
nonisolated private struct Under160: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: min(proposal.height ?? 160, 160))) ?? .zero
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
