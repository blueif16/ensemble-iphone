import Foundation

/// One thing that is watched on one computer: a list of it, or a chat. It stays when nobody watches it any more, so a screen that is opened again
/// has something to show, and goes on from there.
final class Topic {
    /// So long small changes are gathered until they are written. That is always the whole, up to 700 KB for a long chat, so ten minutes in which an agent
    /// writes are five of them and not three hundred. An app that crashes has what stood there up to two minutes before, and the computer has the rest.
    /// A trial has less time.
    static var gathers = Duration.seconds(120)

    /// What stays on the phone. `v`: when the computer wrote the copy that this is
    nonisolated struct Kept: Codable, Sendable {
        var state: Things
        var seq: Int?
        var at: Double
        var v: Double
    }

    let key: String
    let of: Computer
    let what: String
    private let with: JSON
    /// What it is in: a list of all computers, or a chat
    let list: Watched?
    let chat: ChatTopic?
    let id: String
    private unowned let phone: Phone

    private(set) var state: Things? { didSet { places = nil } }
    /// Where each thing stands in `state`, once a change has asked: a list of files has tens of thousands
    private var places: [String: Int]?
    /// The last number it said
    private(set) var seq: Int?
    /// When that was true, by this phone's clock, in milliseconds
    private(set) var at = 0.0
    private(set) var v = 0.0
    /// Where its copy stands in the cloud
    private(set) var n = 0
    /// What is wrong with its copy
    private(set) var note: ChatTopic.Note?
    var error: Refused?
    var used = 0
    private(set) var loaded: Task<Void, Never>?
    private var reading: Task<Void, Never>?
    private var soon: Task<Void, Never>?

    init(_ key: String, _ of: Computer, _ what: String, _ with: JSON, id: String, list: Watched? = nil, chat: ChatTopic? = nil, _ phone: Phone) {
        (self.key, self.of, self.what, self.with, self.id, self.list, self.chat, self.phone) = (key, of, what, with, id, list, chat, phone)
        load()
    }

    /// What it was when this phone had it last, once
    func load() {
        if loaded != nil { return }
        loaded = Task {
            guard let kept = await phone.keep.shown(key, as: Kept.self), state == nil else { return }
            (state, seq, at, v) = (kept.state, kept.seq, kept.at, kept.v)
            tell()
        }
    }

    /// Nobody watches it, and the system needs memory: what is on the disk is read again when somebody does.
    func lighten() {
        if state == nil { return }
        rest()
        forget()
        loaded = nil
    }

    func ask() {
        Task {
            await loaded?.value
            guard of.live, used > 0 else { return }
            of.say(["t": "watch", "id": .string(id), "what": .string(what), "with": with, "after": seq.map { .number(Double($0)) } ?? .null])
        }
    }

    /// With the computer off: what it wrote into the cloud last, when this phone hasn't seen something later. Never an older one than it had.
    func read() async {
        if reading == nil {
            reading = Task {
                await loaded?.value
                do { try await copy() } catch {
                    if (error as? LinkError)?.code != "away" { faults.error("\(self.key) can't be read from the cloud: \(error)") }
                }
                reading = nil
            }
        }
        await reading?.value
    }

    private func copy() async throws {
        guard let room = phone.account.room else { return }
        let it = try await Copies.of(room, of.id, what, with["chat"]?.string, at: at, n: n, note: note != nil, seen: state?.items.contains { $0.kind != "chat" } ?? false)
        guard of.listed else { return }
        if let files = it.files, let chat = with["chat"]?.string { phone.files.cloud.chat(Far.far(of.id, chat), of.id, files) }
        if of.live || used == 0 { return }
        if it.note == .damaged, what != "chat" { of.damaged = true }
        if it.n > 0 { n = it.n }
        if let state = it.state, it.at > at, it.v >= v {
            (self.state, at, v, seq, note, error) = (Things(items: Far.things(of.id, state.items)), it.at, it.v, nil, it.note, nil)
            save()
        } else if state == nil || it.note == .absent { note = it.note }
        // What waits there is shown with its pictures and films
        switch list {
        case .inbox: phone.about((state?.items ?? []).compactMap(\.chat))
        case .asks: phone.about((state?.items ?? []).asked.compactMap(\.msg.thread_id))
        default: break
        }
        tell()
        phone.changed()
    }

    /// `m`: with the ids as this phone knows them (`Far.message`)
    func hear(_ m: Message) {
        at = milliseconds()
        (error, note) = (nil, nil)
        switch m {
        case .now(_, let seq, let now):
            state = now
            self.seq = seq
            tell()
            // The whole is kept at once, because the app can be closed the next moment; small changes are gathered
            save()
        case .change(_, let seq, let set, let gone) where state != nil:
            let worked = chat?.chat?.state == .working
            change(set, Set(gone))
            self.seq = seq
            tell(small: true)
            // What an agent wrote is whole once its turn is over
            if worked, chat?.chat?.state != .working { save() } else { saveSoon() }
        case .text(_, let seq, let item, let at, let add) where grow(item, at, add):
            self.seq = seq
            saveSoon()
        default:
            seq = nil // something is missing: take the whole again
            return ask()
        }
        next()
    }

    /// Of the chat that this is: its files in the cloud that nothing in it shows. None while its computer is there
    fileprivate func beside(_ items: [Item], _ workflow: Flow?) -> [Shown] { of.live ? [] : phone.files.cloud.beside(id: chat!.id, items, workflow) }

    func next() {
        let later = of.later
        of.later = nil
        later?.forEach { $0.ask() }
    }

    /// Everything the computer shows is a list of things with ids; a change replaces some and takes some away.
    private func change(_ set: [Item], _ gone: Set<String>) {
        func found() -> [String: Int] { Dictionary(state!.items.enumerated().map { ($1.id, $0) }) { first, _ in first } }
        var at = places ?? found()
        places = nil // else it is copied with the first new one
        if gone.contains(where: { at[$0] != nil }) {
            state!.items.removeAll { gone.contains($0.id) }
            at = found()
        }
        for x in set {
            if let i = at[x.id] { state!.items[i] = x } else {
                at[x.id] = state!.items.count
                state!.items.append(x)
            }
        }
        places = at
    }

    /// Only the new letters come, with the place where they belong, counted as JavaScript counts.
    private func grow(_ id: String, _ at: Int, _ add: String) -> Bool {
        guard let i = state?.items.lastIndex(where: { $0.id == id }) else { return false }
        nonisolated func more(_ said: Said) -> Said? {
            guard said.text.utf16.count == at else { return nil }
            var said = said
            said.text += add
            return said
        }
        let grown: Item? = switch state!.items[i] {
        case .agent(let x): more(x).map(Item.agent)
        case .person(let x): more(x).map(Item.person)
        case .notice(let x): more(x).map(Item.notice)
        default: nil
        }
        guard let grown else { return false }
        state!.items[i] = grown
        chat?.grew(self, id)
        return true
    }

    func fail(_ why: Refused) {
        error = why
        tell()
        next()
    }

    /// `small`: only some of its things have changed
    func tell(small: Bool = false) {
        if let list { if small { phone.gatherSoon(list) } else { phone.gather(list) } }
        chat?.take(self)
    }

    private func saveSoon() {
        if soon != nil { return }
        soon = Task { [weak self] in
            try? await Task.sleep(for: Self.gathers)
            if !Task.isCancelled { self?.save() }
        }
    }

    func save() {
        soon?.cancel()
        soon = nil
        if used > 0, of.live { at = milliseconds() } // nothing has changed, so it is true now
        if let state { phone.keep.show(key, at: at, Kept(state: state, seq: seq, at: at, v: v)) }
    }

    /// What it was gathering for is over.
    func rest() { if soon != nil { save() } }

    func forget() {
        soon?.cancel()
        (state, seq, soon, at, v, n, note) = (nil, nil, nil, 0, 0, 0, nil)
        tell()
    }

    #if DEBUG
    /// For Phone.sample
    func show(_ items: [Item]) {
        state = Things(items: Far.things(of.id, items))
        tell()
    }
    #endif
}

/// One line of a chat. While its text grows only this changes, not the list, so a row that takes the line redraws alone.
@Observable
final class Line: Identifiable {
    let id: String
    fileprivate(set) var item: Item

    init(_ item: Item) { (id, self.item) = (item.id, item) }
}

/// One chat (`chat` in state.js).
@Observable
final class ChatTopic: Identifiable {
    nonisolated enum Note: String, Codable, Sendable { case coming, damaged, absent }

    let id: String
    /// Its title, agent and state. Nothing until it is known.
    private(set) var chat: Chat?
    /// What was said, done and shown, with the questions
    private(set) var items: [Line] = []
    /// How many items were left out at its beginning
    private(set) var earlier = 0
    private(set) var workflow: Flow?
    /// The first question or permission that isn't answered
    private(set) var question: Question?
    private(set) var isPermission = false
    /// More than one question isn't answered
    private(set) var several = false
    /// When the person last wrote
    private(set) var said: Date?
    /// It isn't there any more, or can't be had
    private(set) var error: Refused?
    /// What is wrong with it when it comes out of its copies: some of it hasn't arrived yet, it can't be read, or none of what was said is there
    private(set) var note: Note?
    /// What the person keeps in the cloud of it and nothing in it shows, while that is where it comes from
    private(set) var beside: [Shown] = []

    @ObservationIgnored private var lines: [String: Line] = [:]
    @ObservationIgnored private var grown: Set<String> = []
    @ObservationIgnored private var showed: ContinuousClock.Instant?

    init(id: String) { self.id = id }

    /// How it is with it, for `status`
    var turn: Turn {
        Turn(state: chat?.state, since: chat?.since, why: chat?.why, question: question.map { .init(words: $0.words, permission: isPermission) }, said: said)
    }

    /// Takes over what changed, and only that: whoever reads the rest hears nothing.
    func take(_ t: Topic) {
        func put<T: Equatable>(_ at: ReferenceWritableKeyPath<ChatTopic, T>, _ v: T) { if self[keyPath: at] != v { self[keyPath: at] = v } }
        put(\.error, t.error)
        put(\.note, t.note)
        put(\.earlier, t.state?.earlier ?? 0)
        let all = t.state?.items ?? []
        var (chat, workflow): (Chat?, Flow?)
        var (wrote, first, may): (String?, Question?, Question?)
        var open = 0
        var shown: [Line] = []
        var now: [String: Line] = [:]
        for x in all {
            switch x {
            case .chat(let c):
                chat = chat ?? c
                continue
            case .workflow(let f):
                workflow = workflow ?? f
                continue
            case .person(let s): wrote = s.at
            case .question(let q):
                if q.isOpen {
                    first = first ?? q
                    open += 1
                }
            case .permission(let q): if q.isOpen { may = may ?? q }
            case .agent, .work, .shown, .notice: break
            default: continue
            }
            let line = lines[x.id] ?? Line(x)
            if line.item != x { line.item = x }
            if now.updateValue(line, forKey: x.id) == nil { shown.append(line) }
        }
        put(\.chat, chat)
        put(\.workflow, workflow)
        put(\.said, date(wrote))
        put(\.question, first ?? may)
        put(\.isPermission, first == nil && may != nil)
        put(\.several, open > 1)
        lines = now
        if items.count != shown.count || !zip(items, shown).allSatisfy(===) { items = shown }
        put(\.beside, t.beside(shown.map(\.item), workflow))
    }

    /// Text that grows arrives up to 16 times a second, and each change of it lays the whole message out anew. It is shown ten times a second. Slower than that
    /// an eye sees steps and no movement; faster it sees no difference, since even a fast agent writes only some words in a tenth of a second.
    static let pace = Duration.milliseconds(100)

    /// The first letters after a pause show at once, what comes after them together.
    func grew(_ t: Topic, _ id: String) {
        let waits = !grown.isEmpty
        grown.insert(id)
        if waits { return }
        Task {
            if let showed { try? await Task.sleep(until: showed + Self.pace) }
            for x in t.state?.items ?? [] where grown.contains(x.id) { if let line = lines[x.id], line.item != x { line.item = x } }
            grown = []
            showed = .now
        }
    }
}
