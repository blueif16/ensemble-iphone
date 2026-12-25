import Foundation

/// What was said, put together from what the recogniser gives. It gives a stretch of the sound several times and better each time; once it is sure, the
/// stretch stays as it is. One that it takes back comes again without words. Not every stretch is ever sure: what stands there last counts.
nonisolated struct Spoken: Equatable, Sendable {
    /// The words in a stretch, which is `from` … `to` in seconds
    nonisolated struct Part: Equatable, Sendable {
        var from, to: Double
        var words: String
        var sure = false
    }
    private var parts: [Part] = []

    mutating func takes(_ new: Part) {
        parts.removeAll { !$0.sure && ($0.from == new.from || $0.from < new.to && new.from < $0.to) }
        guard !new.words.allSatisfy(\.isWhitespace) else { return }
        parts.insert(new, at: parts.firstIndex { $0.from > new.from } ?? parts.endIndex)
    }

    var words: String { Self.said(parts) }

    /// All of it in two: `soft` are the last two words, as long as they may still turn into others
    var halves: (sure: String, soft: String) {
        let all = words, still = parts.reversed().prefix { !$0.sure }.reversed()
        guard !still.isEmpty else { return (all, "") }
        let its = Self.said(Array(still))
        var cut = its.endIndex, left = 2
        its.enumerateSubstrings(in: its.startIndex..., options: [.byWords, .reverse, .substringNotRequired]) { _, at, _, stop in
            cut = at.lowerBound
            left -= 1
            stop = left == 0
        }
        let soft = String(its[cut...])
        return (String(all.dropLast(soft.count)), soft)
    }

    private static func said(_ parts: [Part]) -> String { parts.reduce("") { join($0, $1.words) }.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The recogniser puts the space between two stretches or doesn't. Between two words there is one, and none where the language has none: Chinese,
    /// Japanese, Thai, Lao, Burmese, Khmer
    static func join(_ a: String, _ b: String) -> String {
        guard let last = a.last, let next = b.first else { return a + b }
        let isApart = last.isWhitespace || next.isWhitespace || isDense(last) || isDense(next) || ",.;:!?…)%".contains(next) || "([“‘".contains(last)
        return isApart ? a + b : "\(a) \(b)"
    }
    private static func isDense(_ letter: Character) -> Bool {
        switch letter.unicodeScalars.first!.value {
        case 0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF, 0x3000...0x30FF, 0x31F0...0x31FF, 0x3400...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFF9F, 0x20000...0x3FFFF: true
        default: false
        }
    }
}
