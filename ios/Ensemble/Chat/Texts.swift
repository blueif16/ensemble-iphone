import Foundation

/// The texts of a chat, read once each: only the end of one that grows is read again. Kept as long as its page is open.
final class Texts {
    /// The service's own address, which no link in a text leads to
    nonisolated static let own = WebAddress(Service.standard.absoluteString)?.origin

    private var all: [String: Written] = [:]

    func passages(_ id: String, _ text: String) -> [Passage] {
        var its = all[id] ?? Written()
        its.take(text)
        all[id] = its
        return its.passages
    }

    /// Reads all of a long conversation beside the main actor, the newest first, so that scrolling back finds everything read
    func prepare(_ said: [(id: String, text: String)]) async {
        for from in stride(from: 0, to: said.count, by: 20) {
            for (id, its) in await Self.read(said[from..<min(from + 20, said.count)].filter { all[$0.id] == nil }) where all[id] == nil { all[id] = its }
            if Task.isCancelled { return }
        }
    }
    @concurrent private nonisolated static func read(_ said: [(id: String, text: String)]) async -> [(String, Written)] { said.map { ($0.id, Written($0.text)) } }
}

/// A text with its blocks read to the end
nonisolated struct Written: Sendable {
    private var blocks = Blocks()
    private(set) var passages: [Passage] = []

    init(_ text: String = "") { take(text) }

    mutating func take(_ text: String) {
        let had = blocks.all
        blocks.take(text)
        if blocks.all == had { return }
        let same = zip(had, blocks.all).prefix { $0 == $1 }.count
        passages = passages.prefix(same) + Reading.passages(Array(blocks.all.dropFirst(same)), own: Texts.own, most: Limit.long - had.prefix(same).reduce(0) { $0 + $1.text.utf16.count })
    }
}
