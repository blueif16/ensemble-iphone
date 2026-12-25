import Foundation

/// One of the person's computers: how it is with it, and what is on its way there.
@Observable
final class Computer: Identifiable {
    /// `gone`: it isn't one of the person's, or this phone hasn't heard of it yet
    nonisolated enum State: Sendable { case connecting, live, away, newer, older, gone }
    /// For a state that lasts: nothing while it is fresh, `soon` while connecting, `off` the computer, `offline` this phone
    nonisolated enum Why: Sendable { case soon, off, offline }

    let id: String
    var name = ""
    private(set) var state = State.gone
    var why: Why?
    /// Whether the workspace sees it, and since when it isn't there
    var here = false
    var since: Date?
    /// When it last said something, as long as there is something here to see from then
    @ObservationIgnored var heard: Date?
    /// Whether its copies can't be read
    var damaged = false
    /// What it takes of photos and files, as it said last. Nothing while it hasn't, and when it takes none
    var takes: Takes?

    @ObservationIgnored private weak var phone: Phone?
    @ObservationIgnored private var timers: Task<Void, Never>?
    /// Commands on their way, by their ids
    @ObservationIgnored var asked: [String: (what: String, back: CheckedContinuation<JSON, any Error>)] = [:]
    /// What `file.open` answered, by chat, path and size
    @ObservationIgnored var files: [String: Task<OpenedFile, any Error>] = [:]
    /// Pieces of files on their way, by file and place
    @ObservationIgnored var wanted: [String: Wanted] = [:]
    /// While the first list is on its way: what it is asked for after that
    @ObservationIgnored var later: [Topic]?

    struct Wanted {
        let file: String
        let from: Int
        var data: Data
        var have = 0
        var back: [CheckedContinuation<Data, any Error>]
    }

    init(_ id: String, _ phone: Phone?) {
        (self.id, self.phone) = (id, phone)
        heard = phone?.keep.told("heard@\(id)")?.number.map { Date(timeIntervalSince1970: $0 / 1000) }
    }

    var live: Bool { state == .live }
    var listed: Bool { state != .gone }
    /// It isn't there, as the workspace knows.
    var off: Bool { phone?.account.reached == true && !here && state == .away }
    /// Its name in a sentence; nothing where there is only one: that one is "your computer".
    var called: String { (phone?.computers.count ?? 0) > 1 ? name : "" }

    /// For enrolling several: all are there before anybody hears of one.
    func enter() { state = .connecting }

    func be(_ state: State, _ because: Why? = nil) {
        rest()
        if self.state != state { self.state = state }
        switch state {
        case .live, .gone: say(why: nil)
        case .connecting, .away:
            if phone?.isOffline == true { say(why: .offline) }
            else if let because { say(why: because) }
            else if why == nil || why == .offline {
                say(why: nil)
                timers = Task { [weak self] in
                    // A break shorter than this isn't worth a word; after the second the computer is taken to be off or asleep
                    for (why, wait) in [(Why.soon, 1500), (.off, 6500)] {
                        try? await Task.sleep(for: .milliseconds(wait))
                        guard let self, !Task.isCancelled else { return }
                        say(why: phone?.isOffline == true ? .offline : why)
                        phone?.changed()
                    }
                }
            }
        case .newer, .older: break
        }
        phone?.changed()
    }

    private func say(why: Why?) { if self.why != why { self.why = why } }

    func rest() {
        timers?.cancel()
        timers = nil
    }

    func say(_ message: JSON) { phone?.send(message, to: self) }

    /// Everything that is watched there: asked for, or read out of its copies while it is off. Each computer gives one list first and the others after
    /// that, so with many of them the app opens as with one.
    func follow() {
        guard let phone else { return }
        let all = phone.topics.filter { $0.of === self && $0.used > 0 }
        guard live else {
            guard let first = all.first else { return }
            Task {
                await first.read()
                for t in all.dropFirst() { Task { await t.read() } }
            }
            return
        }
        later = all.isEmpty ? nil : Array(all.dropFirst())
        guard let first = all.first else { return }
        first.ask()
        // One that has nothing new since this phone's last visit says nothing, and all it is asked for is short
        Task {
            await first.loaded?.value
            if first.seq != nil { first.next() }
        }
    }

    /// What waits for an answer that can't come any more. Kept commands go out again, the others say so.
    func lose() {
        let (asked, wanted) = (asked, wanted)
        (self.asked, self.wanted) = ([:], [:])
        asked.values.forEach { $0.back.resume(throwing: Refused(code: "lost")) }
        wanted.values.forEach { w in w.back.forEach { $0.resume(throwing: Refused(code: "lost")) } }
    }

    // ---------- files ----------

    /// Bytes `from` to `to`, both included. The computer may answer in several frames.
    func read(_ file: String, _ from: Int, _ to: Int) async throws -> Data {
        guard live else { throw Refused(code: "away") }
        let key = "\(file)|\(from)"
        return try await withCheckedThrowingContinuation { back in
            if wanted[key] != nil {
                wanted[key]!.back.append(back)
                return
            }
            wanted[key] = Wanted(file: file, from: from, data: Data(count: to - from + 1), back: [back])
            say(["t": "file", "id": .string(Far.bare(file)), "from": .number(Double(from)), "to": .number(Double(to))])
        }
    }

    /// One frame: the length of the file's name, the name, 8 bytes with the place of the first byte (big endian), the bytes
    func piece(_ bytes: Data) {
        heard = .now
        guard let k = bytes.first.map(Int.init), bytes.count >= 9 + k else { return }
        let name = bytes.startIndex + 1
        let id = Far.far(self.id, String(decoding: bytes[name..<name + k], as: UTF8.self))
        guard let at = Int(exactly: bytes[name + k..<name + k + 8].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }) else { return }
        guard let key = wanted.first(where: { $1.file == id && at >= $1.from && at < $1.from + $1.data.count })?.key, var w = wanted.removeValue(forKey: key) else { return }
        let part = bytes[(name + k + 8)...].prefix(w.from + w.data.count - at)
        w.data.replaceSubrange(at - w.from..<at - w.from + part.count, with: part)
        w.have += part.count
        guard w.have >= w.data.count else { return wanted[key] = w }
        w.back.forEach { $0.resume(returning: w.data) }
    }

    /// A file that changed or went while it was read: whoever reads it opens it again.
    func lost(_ file: String, _ error: Refused) {
        for (key, w) in wanted where w.file == file {
            wanted[key] = nil
            w.back.forEach { $0.resume(throwing: error) }
        }
        for (key, f) in files {
            Task { if (try? await f.value)?.file == file, files[key] == f { files[key] = nil } }
        }
    }
}
