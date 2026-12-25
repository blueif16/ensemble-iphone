import SwiftUI
import WidgetKit

// What waits, on the lock screen, where iOS makes one colour of everything: as bright as what is drawn is light

/// In a circle: the heron, and under it how many
struct WaitsRound: View {
    let shown: WaitsShown

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let count = shown.count, count > 0 {
                VStack(spacing: 3) {
                    LiveHeron(.one, 35)
                    Text("\(count)").letters(.title, 22, line: 1).lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 12)
            } else { FixedIcon(.inbox, 30) }
        }
        .foregroundStyle(.white).dynamicTypeSize(.large).accessibilityElement(children: .ignore).accessibilityLabel(shown.says)
    }
}

/// In three lines: how much, the newest one, and what it says. Where that isn't named the sentence alone, larger
struct WaitsLines: View {
    let shown: WaitsShown
    let newest: WaitsOn.Newest?

    var body: some View {
        Group {
            if let newest {
                VStack(alignment: .leading, spacing: 0) {
                    line(shown.says, .semibold).widgetAccentable()
                    line(newest.title, .regular)
                    line(newest.words, .regular).foregroundStyle(.white.opacity(0.75))
                }
            } else {
                HStack(spacing: 10) {
                    if (shown.count ?? 0) > 0 { LiveHeron(.one, 48) }
                    Text(shown.says).letters(.title, 18, line: 21 / 18).minimumScaleFactor(0.8)
                }
            }
        }
        .foregroundStyle(.white).dynamicTypeSize(...DynamicTypeSize.xLarge).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel([shown.says, newest?.title, newest?.words].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ". "))
    }

    private func line(_ words: String, _ face: Face) -> some View { Text(words).letters(face, 14, line: 19 / 14).lineLimit(1) }
}
