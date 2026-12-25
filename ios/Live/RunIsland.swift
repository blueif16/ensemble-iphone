import SwiftUI

// What an agent does, in the Dynamic Island. Its ground is black, whatever the phone's look, so all of it has the night's colours.

/// At the left of the camera, and alone where there is no more room: how far it is, or the heron at the person's turn, or whose it is
struct RunLead: View {
    let shown: RunShown

    var body: some View {
        Group {
            if shown.tone == .turn { LiveHeron(.night, 27) } else if let share = shown.share { RunRing(share: share) } else { LiveMark() }
        }
        .foregroundStyle(.ink).accessibilityElement(children: .ignore).accessibilityLabel(shown.says)
    }
}

/// At its right, in a few letters
struct RunTail: View {
    let shown: RunShown

    var body: some View {
        Group {
            if shown.tone == .turn { Text(W.you).foregroundStyle(.ink) } else if shown.tone == .still {
                // Its computer is away. Of one that couldn't be opened not even that is known
                if shown.stands != nil { FixedIcon(.computer, 20).foregroundStyle(.ink3) }
            } else if let count = shown.count { Text(count).contentTransition(.numericText()).foregroundStyle(.work) } else if let since = shown.since {
                RunTime(since: since, isShort: true).foregroundStyle(.work).multilineTextAlignment(.trailing)
            }
        }
        .typed(.small, .medium).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 52, alignment: .trailing)
        .dynamicTypeSize(.large).accessibilityHidden(true) // the left says all of it
    }
}

/// Opened by a finger that stays on it: at the right of the camera
struct RunOpenedTail: View {
    let shown: RunShown

    var body: some View {
        Group {
            if shown.tone == .turn { Text(W.yourTurn).foregroundStyle(.ink) } else if let since = shown.since { RunTime(since: since) } else { Text(shown.stands ?? "") }
        }
        .typed(.small).foregroundStyle(.ink2).monospacedDigit().lineLimit(1).multilineTextAlignment(.trailing)
        .accessibilityHidden(shown.since == nil) // else it is said below
    }
}

/// Opened: under the camera
struct RunOpened: View {
    let shown: RunShown

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if shown.tone == .turn {
                let asked = shown.now ?? W.yourTurn
                Text(shown.title).typed(.small).foregroundStyle(.ink2).lineLimit(1)
                // A long question in smaller letters, so that all of it stands there
                Text(asked).typed(asked.count > 56 ? .strong : .head).lineLimit(2)
            } else {
                Text(shown.title).typed(.head).lineLimit(shown.stands == nil ? 2 : 1) // one that couldn't be opened has nothing else
                // Without a count what it does is how it stands
                if let words = shown.now ?? (shown.tone == .work && shown.share == nil ? shown.stands : nil) {
                    Text(words).typed(.small).foregroundStyle(.ink2).lineLimit(1).contentTransition(.opacity)
                }
                if let share = shown.share {
                    RunPieces(share: share).padding(.top, 10).padding(.bottom, 7)
                    if let stands = shown.stands { Text(stands).typed(.small).foregroundStyle(.work).monospacedDigit().lineLimit(1).contentTransition(.numericText()) }
                }
            }
        }
        .foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading).dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore).accessibilityLabel(shown.says)
    }
}
