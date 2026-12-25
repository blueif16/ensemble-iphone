import Foundation

/// The notes on a step that waits. They are on the phone from the first letter, for each chat and step, and go to the computer together. Notes on a
/// draft that was replaced come back here with the draft they were about.
@Observable
final class Notes {
    nonisolated struct Of: Codable, Hashable, Sendable {
        var list: [Note] = []
        /// The one that is being written
        var writing: Note?
        var back: Back?
        /// The draft of which the person was told that these notes are about the one before
        var told: String?
    }

    /// Why notes or an approval came back
    nonisolated struct Back: Codable, Hashable, Sendable {
        nonisolated enum Why: String, Codable, Sendable { case approval, notes, refused }

        var why: Why
        var about: String?
        var count: Int?
        var words: String?
        /// The draft it was for
        var of: String?
    }

    @ObservationIgnored weak var phone: Phone?
    @ObservationIgnored private let typed: Typed
    private var all: [String: Of] = [:]

    init(_ typed: Typed) {
        self.typed = typed
        read()
    }

    func read() {
        for k in typed.keys("notes:") { all[String(k.dropFirst(6))] = typed[k]?.decoded(as: Of.self) }
        for k in typed.keys("writing:") { all[String(k.dropFirst(8)), default: Of()].writing = typed[k]?.decoded(as: Note.self) }
    }

    func get(_ chat: String, _ step: String) -> Of { all["\(chat)/\(step)"] ?? Of() }

    func set(_ chat: String, _ step: String, _ change: (inout Of) -> Void) {
        let key = "\(chat)/\(step)"
        let was = get(chat, step)
        var now = was
        change(&now)
        if now.list.isEmpty, now.writing == nil, now.back == nil { now = Of() }
        if now == was { return }
        // The one that is written has a file of its own, so a letter doesn't write the pictures of all the others again
        if now.writing != was.writing { typed.set("writing:\(key)", now.writing.map(JSON.init(encoding:))) }
        var rest = now
        rest.writing = nil
        if (rest.list, rest.back, rest.told) != (was.list, was.back, was.told) { typed.set("notes:\(key)", rest == Of() ? nil : JSON(encoding: rest)) }
        all[key] = now == Of() ? nil : now
    }

    /// All that are written, as one command. `about` is what the person calls the draft. A note written on an earlier draft than the one it is sent for
    /// always has a place, because the path in it says which draft it was.
    func send(_ chat: String, _ step: String, version: String?, about: String) {
        let list = get(chat, step).list
        let notes = list.map { x -> JSON in
            var place = x.place
            if place == nil || place == "", let of = x.of, !of.isEmpty, of != version, let show = x.show, !show.isEmpty {
                place = show + (x.at.map { "#t=\(JSON.number($0).text)" } ?? "")
            }
            return ["words": .string(x.words), "at": x.at.map(JSON.number), "place": place == "" ? nil : place.map(JSON.string)]
        }
        phone?.outbox.put("step.send", ["chat": .string(chat), "step": .string(step), "version": version.map(JSON.string) ?? .null, "notes": .list(notes)], about: about, list: list)
        set(chat, step) { ($0.list, $0.back) = ([], nil) }
    }

    /// Notes that were sent and not taken, or that the person takes back
    func takeBack(_ entry: Entry, _ why: Back? = nil) {
        guard let chat = entry.with["chat"]?.string, let step = entry.with["step"]?.string else { return }
        set(chat, step) { ($0.list, $0.back) = ((entry.list ?? []) + $0.list, why) }
    }

    /// The approval was for a draft that was replaced, or the step no longer waits: the step says so when it is open next, or is now.
    func refused(approval entry: Entry, _ why: Refused) -> Bool {
        guard let chat = entry.with["chat"]?.string, let step = entry.with["step"]?.string else { return false }
        let stale = why.code == "stale"
        set(chat, step) { $0.back = Back(why: stale ? .approval : .refused, about: entry.about, words: why.words, of: stale ? entry.with["version"]?.string : nil) }
        return true
    }

    /// The computer has a newer draft than the one these notes are about, or the step no longer waits: nothing is lost, they go back.
    func refused(notes entry: Entry, _ why: Refused) -> Bool {
        guard let list = entry.list else { return false }
        let stale = why.code == "stale"
        takeBack(entry, Back(why: stale ? .notes : .refused, about: entry.about, count: list.count, words: why.words, of: stale ? entry.with["version"]?.string : nil))
        return true
    }

    /// All words, also of the one that is being written
    var words: [String] { all.keys.sorted().flatMap { all[$0]!.list.map(\.words) + [all[$0]!.writing?.words ?? ""] } }

    /// What was typed for a phone that isn't connected any more is gone from the disk already.
    func forget() { all = [:] }
}
