import Foundation

/// What the person typed, approved, stopped or answered. It is on the phone before it is sent, and goes out again under the same id until its
/// computer has answered, so it arrives once.
nonisolated struct Entry: Codable, Hashable, Sendable, Identifiable {
    /// The command's id. A computer runs the same one once.
    var id: String
    /// The workspace it was written in
    var account: String?
    /// The computer it is for, by the name it has when it was written
    var to: Device
    var what: String
    var with: JSON
    /// In milliseconds since 1970
    var at: Double
    /// It was sent before, and may have arrived, so it can't be taken back any more
    var went: Bool?
    var error: Refused?
    /// `chat` on the entry itself: the command has no place for it (`window.answer`)
    var chat: String?
    /// What the person calls the draft it is about
    var about: String?
    /// What the button said that they pressed, for a command without words of its own
    var said: String?
    /// The notes it sends, to go back
    var list: [Note]?
    /// They only pressed the button that takes it
    var pressed: Bool?
    /// Of a message: the last one of theirs in the chat when it was written; empty when there was none, nothing when the chat wasn't known
    var after: String?
    /// The photos and files that go with it (`Parcels`), in the person's order
    var files: [String]?
    /// Written on a notification (Notify/Answering.swift)
    var rang: Rang?
}

@Observable
final class Outbox {
    /// Only what was written for these computers: when this phone is connected to somebody else's, the rest stays here and is never sent there
    private(set) var list: [Entry] = []
    private(set) var every: [Entry] = []

    @ObservationIgnored weak var phone: Phone?
    @ObservationIgnored private let typed: Typed
    @ObservationIgnored private var waiting: [String: CheckedContinuation<Result<JSON, Refused>?, Never>] = [:]
    /// On their way, until their answer is taken in here: between the two nobody may take one for new and send it once more
    @ObservationIgnored private var under: Set<String> = []
    /// The entry whose refusal the screen that is open says itself: the answer to a review. One that waited on the phone meanwhile stands in its chat with
    /// the reason.
    @ObservationIgnored var inFront: String?

    init(_ typed: Typed) {
        self.typed = typed
        read()
    }

    func read() {
        every = (typed["outbox"]?.list ?? []).compactMap { $0.decoded(as: Entry.self) }
        list = every.filter { $0.account == typed["account"]?.string }
    }

    // On the disk first
    private func keep(_ all: [Entry]) {
        typed.set("outbox", JSON(encoding: all))
        every = all
        changed()
        phone?.parcels.sweep()
    }

    func changed() {
        let now = every.filter { $0.account == typed["account"]?.string }
        if now != list { list = now }
        phone?.asks.changed()
        phone?.recount()
    }

    func others(than account: String) -> [Entry] { every.filter { $0.account != account } }
    /// These are all that there are.
    func put(_ all: [Entry]) { keep(all) }

    /// `of`: the computer it is for, when nothing in the command says it
    @discardableResult
    func put(_ what: String, _ with: JSON, of: Computer? = nil, about: String? = nil, said: String? = nil, chat: String? = nil, list: [Note]? = nil, pressed: Bool = false, after: String? = nil, files: [String] = [], rang: Rang? = nil) -> Entry {
        let c = of ?? phone!.whose(command: with)
        let entry = Entry(
            id: UUID().uuidString.lowercased(), account: typed["account"]?.string, to: Device(id: c.id, name: c.name), what: what, with: with, at: milliseconds(),
            chat: chat, about: about, said: said, list: list, pressed: pressed ? true : nil, after: after, files: files.isEmpty ? nil : files, rang: rang)
        keep(every + [entry])
        flush(c)
        return entry
    }

    /// What was sent with the share sheet, with its files. It keeps the id that it got there, so it goes once
    func take(_ m: Handed.Message, _ files: [String]) {
        let c = phone!.whose(Device(id: m.computer, name: "")), what = m.chat == nil ? "chat.new" : "chat.send"
        keep(every + [Entry(
            id: m.id, account: m.account, to: Device(id: c.id, name: c.name), what: what, with: ["chat": m.chat.map(JSON.string), "words": .string(m.words)], at: milliseconds(),
            said: files.isEmpty ? nil : W.n(files.count, "file"), files: files.isEmpty ? nil : files)])
        flush(c)
    }

    /// Once the computer has answered: what came of it, or the refusal. Nothing when the person took it back.
    func came(_ entry: Entry) async -> Result<JSON, Refused>? {
        guard every.contains(where: { $0.id == entry.id }) else { return nil }
        return await withCheckedContinuation { back in waiting.updateValue(back, forKey: entry.id)?.resume(returning: nil) }
    }

    private func answered(_ id: String, _ it: Result<JSON, Refused>?) { waiting.removeValue(forKey: id)?.resume(returning: it) }

    func of(_ chat: String) -> [Entry] { list.filter { ($0.with["chat"]?.string ?? $0.chat) == chat } }

    func whose(_ e: Entry) -> Computer { phone!.whose(e.to) }

    /// Its computer isn't one of the person's any more: it never goes out
    func left(_ e: Entry) -> Bool { !whose(e).listed }

    /// What the person did here about a step that waits (`status` takes it as `sent`)
    func done(_ chat: String, _ step: String? = nil) -> Sent? {
        guard let e = of(chat).first(where: { $0.error == nil && ($0.what == "step.send" || $0.what == "step.approve") && (step == nil || $0.with["step"]?.string == step) }) else { return nil }
        let its = phone!.whose(chat)
        let approved = e.what == "step.approve"
        let chose = e.pressed == true
        return Sent(did: approved ? .approved : chose ? .chose : .notes, notes: approved || chose ? nil : e.with["notes"]?.list?.count, kept: !its.live, called: its.called, entry: e)
    }

    /// Whether this thing of the Inbox has its answer here
    func has(_ x: InboxItem) -> Bool {
        guard let chat = x.chat else { return false }
        return of(chat).contains { e in
            if e.error != nil { return false }
            if let request = e.with["request"]?.string, !request.isEmpty { return request == x.id }
            return x.kind == .step && x.step != nil && e.with["step"]?.string == x.step?.id
        }
    }

    /// The messages that stand in the chat already. A computer shows a message to everyone before it answers the phone that sent it, and the contract
    /// doesn't say that the two are one. So what stands among the messages after the last one there was when it was written isn't shown twice.
    func arrived(in chat: ChatTopic) -> Set<String> {
        let sent = of(chat.id).filter { $0.what == "chat.send" && $0.error == nil && $0.after != nil }
        // With nothing on its way no message is read, or whoever asks would be asked again with every word that an agent writes
        if sent.isEmpty { return [] }
        let theirs = chat.items.compactMap { if case .person(let s) = $0.item { s } else { nil } }
        var taken = Set<String>()
        var there = Set<String>()
        for e in sent {
            guard let after = e.after else { continue }
            var from = 0
            if !after.isEmpty {
                guard let i = theirs.firstIndex(where: { $0.id == after }) else { continue }
                from = i + 1
            }
            guard let x = theirs[from...].first(where: { $0.text == e.with["words"]?.string && !taken.contains($0.id) }) else { continue }
            taken.insert(x.id)
            there.insert(e.id)
        }
        return there
    }

    /// The person takes it back, or takes out one that was refused.
    func drop(_ id: String) {
        remove(id)
        answered(id, nil)
    }

    private func remove(_ id: String) {
        // What the phone said of it is over with it
        if every.contains(where: { $0.id == id && $0.rang != nil }) { Notify.notices?.take([id]) }
        keep(every.filter { $0.id != id })
    }

    private func change(_ id: String, _ how: (inout Entry) -> Void) {
        var all = every
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        how(&all[i])
        keep(all)
    }

    func again(_ id: String) {
        phone?.parcels.retry(every.first { $0.id == id }?.files ?? [])
        change(id) { $0.error = nil }
        phone?.computers.forEach(flush)
    }

    /// Whether something can go out now, or as soon as its computer answers
    var goes: Bool { list.contains { $0.error == nil && [.live, .connecting].contains(whose($0).state) && phone?.parcels.share(of: $0.files) == nil } }

    /// Sends what waits for this computer, whatever the others do.
    func flush(_ c: Computer) { Task { await send(c) } }

    private func send(_ c: Computer) async {
        // The chats where a message with files hasn't arrived yet: what was written there after it waits for it
        var behind = Set<String>()
        for id in list.filter({ whose($0) === c }).map(\.id) {
            guard c.live, let phone else { return }
            guard let e = list.first(where: { $0.id == id }), e.error == nil else { continue }
            // No computer refuses this one when it is too late: the workspace knows whether it still rings
            if let ring = e.rang?.only {
                guard let still = phone.notify.rings(ring) else { continue }
                if !still {
                    drop(id)
                    phone.notify.refused(e, Refused(code: "gone"))
                    continue
                }
            }
            let chat = e.what == "chat.send" ? e.with["chat"]?.string : nil
            if let chat, behind.contains(chat) { continue }
            guard let files = e.files else {
                if c.asked[id] == nil, await !sends(e, e.with, c) { return }
                continue
            }
            if c.asked[id] == nil {
                do {
                    if let its = try phone.parcels.named(files, for: c) { goesAlone(e, its, c) }
                } catch {
                    change(id) { $0.error = error as? Refused }
                    continue
                }
            }
            if let chat { behind.insert(chat) }
        }
    }

    /// Its computer fetches the files first, which may take minutes. What is for other chats doesn't wait for that
    private func goesAlone(_ e: Entry, _ files: JSON, _ c: Computer) {
        Task {
            guard c.asked[e.id] == nil, list.contains(where: { $0.id == e.id }) else { return }
            var with = e.with
            with["sent"] = files
            // The computer may not reach the service just now
            if await !sends(e, with, c) { try? await Task.sleep(for: .seconds(30)) }
            flush(c)
        }
    }

    /// Whether the next one can go now. It can't when the connection has ended before there was an answer
    private func sends(_ e: Entry, _ with: JSON, _ c: Computer) async -> Bool {
        guard let phone else { return false }
        guard under.insert(e.id).inserted else { return true }
        defer { under.remove(e.id) }
        if e.went != true { change(e.id) { $0.went = true } }
        do {
            let ok = try await phone.ask(e.what, with, of: c, id: e.id)
            remove(e.id)
            answered(e.id, .success(ok))
        } catch {
            let why = error as? Refused ?? Refused(code: "failed")
            if why.code == "lost" || why.code == "away" { return false }
            if hasPlace(e, why) { remove(e.id) } else { change(e.id) { $0.error = why } }
            phone.notify.refused(e, why)
            answered(e.id, .failure(why))
        }
        return true
    }

    // Some refusals have their own place to go, such as the notes on a draft that was replaced.
    private func hasPlace(_ e: Entry, _ why: Refused) -> Bool {
        switch e.what {
        case "step.approve": phone?.notes.refused(approval: e, why) ?? false
        case "step.send": phone?.notes.refused(notes: e, why) ?? false
        case "chat.stop": true // there was nothing to stop any more
        case "window.answer": e.id == inFront || e.chat == nil
        default: false
        }
    }
}
