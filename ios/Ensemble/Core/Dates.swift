import Foundation

/// A time as the computers write it: `2026-12-15T17:09:00Z`, with or without parts of a second, or with its distance from UTC. Read by hand,
/// because every list is sorted by it at every change. Nothing when it isn't one.
nonisolated func date(_ words: String?) -> Date? {
    guard var words else { return nil }
    return words.withUTF8 { b -> Date? in
        nonisolated func number(_ from: Int, _ count: Int) -> Int? {
            guard from + count <= b.count else { return nil }
            var n = 0
            for i in from..<from + count {
                guard (48...57).contains(b[i]) else { return nil }
                n = n * 10 + Int(b[i] - 48)
            }
            return n
        }
        nonisolated func at(_ i: Int, _ c: Character) -> Bool { i < b.count && b[i] == c.asciiValue }
        guard at(4, "-"), at(7, "-"), at(10, "T"), at(13, ":"), let y = number(0, 4), let mo = number(5, 2), let d = number(8, 2), let h = number(11, 2), let m = number(14, 2),
              (1...12).contains(mo), (1...31).contains(d), h < 25, m < 60 else { return nil }
        var i = 16
        var s = 0.0
        if at(i, ":") {
            guard let whole = number(i + 1, 2) else { return nil }
            s = Double(whole)
            i += 3
            if at(i, ".") {
                i += 1
                var part = 0.1
                while i < b.count, let n = number(i, 1) {
                    s += Double(n) * part
                    part /= 10
                    i += 1
                }
            }
        }
        var away = 0
        if at(i, "+") || at(i, "-") {
            guard let oh = number(i + 1, 2), let om = number(at(i + 3, ":") ? i + 4 : i + 3, 2) else { return nil }
            away = (oh * 60 + om) * (at(i, "-") ? -1 : 1)
        } else if !at(i, "Z") { return nil }
        // The days since 1970 (Howard Hinnant's `days_from_civil`)
        let year = mo <= 2 ? y - 1 : y
        let era = year / 400
        let ofEra = year - era * 400
        let ofYear = (153 * (mo + (mo > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let days = era * 146_097 + ofEra * 365 + ofEra / 4 - ofEra / 100 + ofYear - 719_468
        return Date(timeIntervalSince1970: Double(days * 86400 + (h * 60 + m - away) * 60) + s)
    }
}

/// Now, in milliseconds since 1970, as the computers and the workspace count
nonisolated func milliseconds() -> Double { (Date.now.timeIntervalSince1970 * 1000).rounded(.down) }
