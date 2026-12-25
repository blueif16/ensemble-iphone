import Foundation
#if os(iOS)
import ActivityKit

/// What Apple carries and hands to the lock screen: a number that says nothing, and what is sealed. Its messages name this type and its two fields.
nonisolated struct RunAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable { var sealed: String }
    var run: String
}
#endif

/// What an agent does in a chat, as its computer has sealed it (crates/ensemble-host/src/tell/live.rs). Times are seconds since 1970.
nonisolated struct AgentRun: Codable, Equatable {
    enum Stands: String, Codable { case works, yours, over, failed }

    var title: String
    var `is`: Stands
    /// What the agent does, what it asks, or why it stopped
    var now: String?
    /// In a workflow: the step in work, and how many of its parts are done, or of the steps
    var step: String?
    var done: Int?
    var of: Int?
    /// Since when it stands like this. Of one that is over or has failed: when the work began
    var since: Double
    var open: String
    /// When all of this was so
    var at: Double
}

/// The same as it is said, wherever it stands on the lock screen or in the Dynamic Island
nonisolated struct RunShown: Equatable {
    /// `still`: nobody has said for a while how it goes
    nonisolated enum Tone { case work, turn, over, bad, still }
    /// How many of the parts are done. They are real ones, so one sees each being finished
    nonisolated struct Share: Equatable { let done, of: Int }

    let title: String
    /// What the agent does, beside how far it is, or what it asks
    var now: String?
    /// In a few words how it stands: "Clips, 9 of 14", "Done", "As of 16:02". Where there is nothing to count that is what the agent does
    var stands: String?
    var share: Share?
    /// While the agent works a clock goes on from here
    var since: Date?
    /// How long it has worked, once it is over
    var took: String?
    let tone: Tone
    var opens: URL?

    /// `run`: nothing when it couldn't be opened. `isStale`: the computer hasn't said anything for so long that what goes on may be over. How far it was and a
    /// clock that goes on would be made up then, so there is only what was so last, and when that was.
    init(_ run: AgentRun?, isStale: Bool) {
        guard let run else {
            (title, tone) = (isStale ? W.openToSee : W.oneAtWork, isStale ? .still : .work)
            return
        }
        (title, now, opens) = (run.title, run.now, URL.inApp(run.open))
        let asOf = isStale ? W.asOf(W.hour(Date(timeIntervalSince1970: run.at))) : nil
        switch run.is {
        case .works:
            tone = isStale ? .still : .work
            if let asOf { stands = asOf } else {
                since = Date(timeIntervalSince1970: run.since)
                if let done = run.done, let of = run.of, of > 0, (0...of).contains(done) {
                    share = Share(done: done, of: of)
                    stands = [run.step, W.ofMany(done, of)].compactMap(\.self).joined(separator: ", ")
                } else { (now, stands) = (nil, run.now ?? run.step ?? W.working) }
            }
        case .yours:
            tone = .turn
            (now, stands) = (run.now ?? W.yourTurn, asOf)
        case .over:
            tone = .over
            stands = W.finished
            let long = W.minutes(run.at - run.since)
            (now, took) = (nil, long.isEmpty ? nil : W.workedFor(long))
        case .failed:
            tone = .bad
            stands = W.stopped
        }
    }

    /// For the least room: "9/14", and "44 %" where that would be long
    var count: String? { share.map { $0.of > 99 ? "\($0.done * 100 / $0.of) %" : "\($0.done)/\($0.of)" } }

    /// All of it as one sentence after the other, for whoever hears it
    var says: String { [title, tone == .turn && now != W.yourTurn ? W.yourTurn : nil, now, stands, took].compactMap(\.self).joined(separator: ". ") }
}
