import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Looking around with an example, before this phone is connected to anything: for whoever hasn't got Ensemble on a computer yet, and for Apple's reviewer,
// who can't get into the app any other way. Behind it is a computer that lives in the app and speaks the messages of a real one
// (remote-control-build.md, "The messages"), so every page goes its usual way. Nothing leaves the phone, nothing rings, and nothing stays.
extension Phone {
    private static let examples = URL.temporaryDirectory.appending(path: "ensemble-example")

    /// Connected to the example's computer, in a folder of its own
    static func example() -> Phone {
        let its = Joined(id: String(repeating: "e", count: 32), used: .now, rights: "take_part", computers: [ExampleComputer.its], again: false)
        let phone = Phone(folder: examples.appending(path: UUID().uuidString), wires: Wires(
            joined: { [its] }, forget: { _ in }, connect: { _, ear in ExampleComputer(ear) }, carrier: { nil }, handed: { nil }, isExample: true))
        phone.keep.set(none: true)
        return phone
    }

    /// The person has left it
    func endExample() async {
        await sleep()
        try? FileManager.default.removeItem(at: keep.folder)
    }
    static func clearExamples() { try? FileManager.default.removeItem(at: examples) }
}

/// The example's computer. What it has is in `ExampleThings`; here it is watched and asked, as a real one is, and its agents take their time over an answer.
final class ExampleComputer: Wire {
    static let its = Device(id: String(repeating: "e", count: 32), name: W.exampleName)
    /// Where its files lie. A trial has no bundle, and less time.
    static var file: (String) -> URL? = { Bundle.main.url(forResource: $0, withExtension: nil) }
    static var pace = 1.0

    private struct Watch {
        let what, chat: String
        var had: [Item]
        var seq = 1
    }

    private let ear: any LinkListener
    private var things = ExampleThings()
    private var watches: [String: Watch] = [:]
    /// What the agents do, by their chats, one thing after the other
    private var busy: [String: Task<Void, Never>] = [:]
    /// Files that were opened, by the names they were given
    private var opened: [String: Data] = [:]
    private var closed = false

    init(_ ear: any LinkListener) {
        self.ear = ear
        ear.opened(Self.its.id)
    }

    func close() {
        closed = true
        busy.values.forEach { $0.cancel() }
    }

    func send(_ frame: Frame, to computer: String) {
        guard !closed, case .text(let text) = frame, let m = JSON(text), let kind = m["t"]?.string else { return }
        let id = m["id"]?.string ?? "", what = m["what"]?.string ?? "", with = m["with"] ?? [:]
        switch kind {
        case "hello": say(["t": "hello", "v": 1, "machine": ["id": "example", "name": .string(Self.its.name)], "rights": "take_part", "products": .string(PRODUCT)])
        case "watch":
            let chat = with["chat"]?.string ?? ""
            guard let items = things.shown(what, chat) else { return say(["t": "error", "id": .string(id), "error": ["code": "gone", "words": .string(W.goneChat)]]) }
            watches[id] = Watch(what: what, chat: chat, had: items)
            say(["t": "now", "id": .string(id), "seq": 1, "state": ["items": JSON(encoding: items)]])
        case "unwatch": watches[id] = nil
        case "file": piece(of: id, m["from"]?.int ?? 0, m["to"]?.int ?? 0)
        case "do":
            Task {
                var answer: JSON = ["t": "done", "id": .string(id)]
                do { answer["ok"] = try await does(what, with) } catch {
                    let why = error as? Refused ?? Refused(code: "failed")
                    answer["error"] = ["code": .string(why.code), "words": .string(why.words)]
                }
                changed()
                say(answer)
            }
        default: break
        }
    }

    private func say(_ m: JSON) { if !closed { ear.came(.text(m.text), from: Self.its.id) } }

    /// What is new goes to whatever watches it
    private func changed() {
        for (id, watch) in watches {
            let now = things.shown(watch.what, watch.chat) ?? []
            let had = Dictionary(watch.had.map { ($0.id, $0) }) { a, _ in a }, there = Set(now.map(\.id))
            let new = now.filter { had[$0.id] != $0 }, gone = watch.had.map(\.id).filter { !there.contains($0) }
            if new.isEmpty, gone.isEmpty { continue }
            watches[id] = Watch(what: watch.what, chat: watch.chat, had: now, seq: watch.seq + 1)
            say(["t": "change", "id": .string(id), "seq": .number(Double(watch.seq + 1)), "set": JSON(encoding: new), "gone": .list(gone.map(JSON.string))])
        }
    }

    // ---------- what it is asked ----------

    private func does(_ what: String, _ with: JSON) async throws -> JSON {
        func words(_ k: String) -> String { with[k]?.string ?? "" }
        let chat = words("chat")
        switch what {
        case "file.open": return try await open(words("path"))
        case "project.list": return ["projects": JSON(encoding: things.projects)]
        case "workflow.list": return ["workflows": JSON(encoding: ExampleThings.workflows)]
        case "push.off": return [:]
        case "chat.new", "workflow.run":
            let id = things.begins(words("words"), agent: with["agent"]?.string, project: with["project"]?.string, workflow: ExampleThings.workflows.first { $0.id == words("workflow") })
            answers(id)
            return ["chat": .string(id)]
        default: break
        }
        guard things.has(chat) else { throw Refused(code: "gone", words: W.goneChat) }
        switch what {
        case "chat.send":
            things.hears(chat, words("words"))
            answers(chat)
        case "chat.stop":
            busy.removeValue(forKey: chat)?.cancel()
            things.stops(chat)
        case "chat.answer":
            let its = things.answers(chat, with)
            answers(chat, ExampleThings.titled(its))
        case "step.approve", "step.send": return ["step": JSON(encoding: try step(chat, words("step"), with, approves: what == "step.approve"))]
        case "chat.rename": things.rename(chat, words("title"))
        case "chat.pin": things.pin(chat, with["pinned"]?.bool ?? false)
        case "chat.archive":
            busy.removeValue(forKey: chat)?.cancel()
            things.archive(chat)
        default: throw Refused(code: "unknown")
        }
        return [:]
    }

    /// An approval, one of several, or notes. What comes of it is in `goesOn`
    private func step(_ chat: String, _ id: String, _ with: JSON, approves: Bool) throws -> Step {
        guard let step = things[chat].chat.workflow?.steps.first(where: { $0.id == id }), step.isYours() else { throw Refused(code: "gone") }
        guard step.version() == with["version"]?.string else { throw Refused(code: "stale") }
        let notes = with["notes"]?.list ?? [], said = notes.map { $0["words"]?.string ?? "" }, chose = !approves && said == [W.thisOne]
        things.answers(chat, id, You(did: approves ? "approved" : chose ? "chose" : "notes", notes: approves || chose ? nil : notes.count, first: approves ? nil : said.first, at: ExampleThings.ago(0)))
        things.hears(chat, approves ? "\(W.approve): \(step.draft().words)" : said.joined(separator: "\n"), files: chose ? notes.compactMap { $0["place"]?.string } : [])
        works(on: chat) { [self] in try await goesOn(chat) }
        return things[chat].chat.workflow!.steps.first { $0.id == id }!
    }

    // ---------- what its agents do ----------

    // One thing after the other. Stop ends all of it
    private func works(on chat: String, _ act: @escaping () async throws -> Void) {
        let before = busy[chat]
        busy[chat] = Task {
            await before?.value
            if !Task.isCancelled { try? await act() }
        }
    }

    private func takes(_ chat: String, _ seconds: Double, _ doing: String) async throws {
        try Task.checkCancellation()
        things.works(chat, doing)
        changed()
        try await Task.sleep(for: .seconds(seconds * Self.pace))
        try Task.checkCancellation() // the chat can be gone
    }

    private func answers(_ chat: String, _ words: String = ExampleThings.nobodyReads) {
        works(on: chat) { [self] in
            try await takes(chat, 1.5, "Thinking")
            things.says(chat, words)
            changed()
            try await goesOn(chat) // it was stopped in the middle of something
        }
    }

    /// What the person's word on a step comes to
    private func goesOn(_ chat: String) async throws {
        guard let step = things[chat].answered, let did = step.round?.you?.did else { return }
        switch did {
        case "approved", "chose":
            try await takes(chat, 2, "Writing it down")
            things.finishes(chat, step.id)
            things.says(chat, did == "chose" ? ExampleThings.chosen : ExampleThings.approved)
        default:
            try await takes(chat, 2, "Reading your notes")
            if step.rounds.count == 2 { try await takes(chat, 4, "Rendering the film") }
            if things.drawsAgain(chat, step.id) { things.says(chat, ExampleThings.another) } else {
                things.answers(chat, step.id, nil)
                things.says(chat, ExampleThings.noOther)
            }
        }
        changed()
    }

    // ---------- its files ----------

    /// `film-v002.mp4#t=9` is the picture at that second
    private func open(_ path: String) async throws -> JSON {
        let parts = path.split(separator: "#"), name = parts.first?.split(separator: "/").last.map(String.init) ?? ""
        guard let file = Self.file(name) else { throw Refused(code: "gone") }
        let isFilm = Kinds.isFilm(name), second = parts.count > 1 && parts[1].hasPrefix("t=") ? Double(parts[1].dropFirst(2)) : nil
        let id = second == nil ? name : "\(name)#\(parts[1])", isStill = isFilm && second != nil
        if opened[id] == nil { opened[id] = try await isStill ? Self.still(file, second!) : Data(contentsOf: file, options: .mappedIfSafe) }
        return [
            "file": .string(id), "bytes": .number(Double(opened[id]!.count)), "kind": isStill ? "image/jpeg" : isFilm ? "video/mp4" : "image/webp",
            "width": isFilm ? 640 : nil, "height": isFilm ? 360 : nil, "seconds": isFilm && !isStill ? 12 : nil,
        ]
    }

    @concurrent private nonisolated static func still(_ film: URL, _ second: Double) async throws -> Data {
        let frames = AVAssetImageGenerator(asset: AVURLAsset(url: film))
        // Exactly this one: a scene lasts two seconds
        frames.requestedTimeToleranceBefore = .zero
        frames.requestedTimeToleranceAfter = .zero
        let picture = try await frames.image(at: CMTime(seconds: min(second, 11.9), preferredTimescale: 600)).image
        let out = NSMutableData()
        guard let into = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw Refused(code: "failed") }
        CGImageDestinationAddImage(into, picture, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(into) else { throw Refused(code: "failed") }
        return out as Data
    }

    /// One frame: the length of the file's name, the name, 8 bytes with the place of the first byte, and the bytes (`Computer.piece`)
    private func piece(of id: String, _ from: Int, _ to: Int) {
        guard let all = opened[id], from >= 0, from <= to, from < all.count else { return say(["t": "error", "id": .string(id), "error": ["code": "gone"]]) }
        var frame = Data([UInt8(id.utf8.count)]) + Data(id.utf8)
        withUnsafeBytes(of: UInt64(from).bigEndian) { frame.append(contentsOf: $0) }
        frame += all[from...min(to, all.count - 1)]
        ear.came(.bytes(frame), from: Self.its.id)
    }
}
