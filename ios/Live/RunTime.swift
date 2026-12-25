import SwiftUI

/// How long the agent has been at it: "12 min", and for the least room "12m", then "1h". iOS lets it go on without anybody drawing it anew. No seconds, and never
/// "12:40", which would be a time of day.
struct RunTime: View {
    let since: Date
    var isShort = false

    var body: some View {
        // The computer's clock may be a little before the phone's
        Text(TimeDataSource<Date>.durationOffset(to: min(since, .now)), format: how).monospacedDigit().lineLimit(1)
    }

    private var how: Duration.UnitsFormatStyle {
        .units(allowed: [.hours, .minutes], width: isShort ? .narrow : .abbreviated, maximumUnitCount: isShort ? 1 : nil, fractionalPart: .hide(rounded: .down))
            .locale(Locale(identifier: "en"))
    }
}
