import Foundation

/// What of the person's lies in our cloud, by when it goes: first what waits for an answer and what the person keeps, if there is any, then each week from
/// today on. All that is there is in exactly one column (cloud/account/page.js, `columns`). The service clears up once a day, so something may still be
/// there that was to go before; it stands under today.
nonisolated struct Days: Equatable, Sendable {
    nonisolated enum Kind: Hashable, Sendable { case waits, stays, week(Int) }
    nonisolated struct Column: Equatable, Sendable, Identifiable {
        let kind: Kind
        /// Its first and its last day, from today
        let days: ClosedRange<Int>
        /// How many chats
        let n: Int
        let files: [Has.File]
        var id: Kind { kind }
        var isEmpty: Bool { n == 0 && files.isEmpty }
        var isWeek: Bool { if case .week = kind { true } else { false } }
        /// "24 to 27 December"
        var name: String {
            switch kind {
            case .waits: A.waits
            case .stays: A.kept
            case .week: A.span(Days.at(days.lowerBound), Days.at(days.upperBound))
            }
        }
    }
    let all: [Column]

    /// `day`: so many days from today
    nonisolated private enum On { case waits, day(Int), stays }

    private static func at(_ day: Int) -> Date { A.calendar.date(byAdding: .day, value: day, to: A.calendar.startOfDay(for: .now))! }
    private static func day(_ at: Date) -> Int { max(0, -A.daysAgo(at)) }

    init(_ has: Has) {
        var files: [(on: On, its: Has.File)] = [], chats: [(on: On, n: Int)] = []
        for one in has.cloud {
            for file in one.files { files.append((file.stays ? On.stays : file.until.map { On.day(Self.day($0)) } ?? On.waits, file)) }
            for its in one.goes { chats.append((On.day(Self.day(its.at)), its.n)) }
            chats.append((On.stays, one.stay))
        }
        nonisolated func column(_ kind: Kind, _ days: ClosedRange<Int>, _ has: (On) -> Bool) -> Column {
            Column(kind: kind, days: days, n: chats.filter { has($0.on) }.reduce(0) { $0 + $1.n }, files: files.filter { has($0.on) }.map(\.its))
        }
        let last = (files.map(\.on) + chats.map(\.on)).reduce(30) { if case .day(let n) = $1 { max($0, n) } else { $0 } }
        // A week begins on Monday, and the first one today
        let starts = [0] + (1...last).filter { A.calendar.component(.weekday, from: Self.at($0)) == 2 }
        let weeks = starts.enumerated().map { i, from in from...(i + 1 < starts.count ? starts[i + 1] - 1 : last) }
        all = [column(.waits, 0...0) { if case .waits = $0 { true } else { false } }, column(.stays, 0...0) { if case .stays = $0 { true } else { false } }].filter { !$0.isEmpty }
            + weeks.enumerated().map { i, days in column(.week(i), days) { if case .day(let n) = $0 { days.contains(n) } else { false } } }
    }
}
