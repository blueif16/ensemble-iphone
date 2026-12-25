import Foundation
import Network
import OSLog

/// What goes wrong without anybody being told
nonisolated let faults = Logger(subsystem: "Ensemble", category: "core")

/// The person's computers, which are all alike here: one link, and for each computer what it shows (watches), what the person asks of it
/// (commands), and what is kept for later. The only place that writes the contract's messages (remote-control-build.md, "The messages").
/// While a computer is off, what it shows comes out of its copies in the cloud (Copies.swift). Every id says which computer the thing is on
/// (Far.swift). As phone/computer.js.
///
/// One `Phone` is in the environment. A screen says what it shows with `.watching(.chats)` or `.watching(chat: id)` and reads the properties here;
/// they keep what they had while nobody watches.
@Observable
final class Phone {
    let account = Account()
    let outbox: Outbox
    let asks = Asks()
    let notes: Notes
    let parcels: Parcels
    let files = Files()
    let keep: Keep
    let notify = Notify()
    let lockScreen = LockScreen()

    /// All that the person has
    private(set) var computers: [Computer] = []

    /// Of which lists at least one computer has said something. Before that nothing is known: neither "No chats yet" nor a number.
    private(set) var known: Set<Watched> = []
    /// What waits for the person, the newest first, without what has its answer here already and what `asks` has
    private(set) var inbox: [InboxItem] = []
    /// How much waits for the person, reviews too: for the badge
    var waits: Int { inbox.count + asks.list.count }
    /// Every chat, by when something last happened
    private(set) var chats: [Chat] = []
    /// Those where an agent is at work, the one that began last first
    private(set) var working: [Chat] = []
    /// The projects of the chats
    private(set) var projects: [Project] = []
    /// The computers' workflows, to run
    private(set) var workflows: [Workflow] = []
    private(set) var machines: [Machine] = []
    private var inProject: [String: [Chat]] = [:]
    private var folders = Folders()
    // The folders whose files a screen has asked for: they come with every new `folders`. And what few files came of one that was asked for since
    @ObservationIgnored private var opened: Set<String> = []
    @ObservationIgnored private var inside: [String: [ProjectFile]] = [:]
    // How often `folders` had to be made, and whether somebody makes them
    @ObservationIgnored private var sorted = 0
    @ObservationIgnored private var sorting = false
    // When the lists of chats were put together last, and who does it next
    @ObservationIgnored private var gathered: ContinuousClock.Instant?
    @ObservationIgnored private var gathers: Task<Void, Never>?

    /// This phone has no connection at all.
    private(set) var isOffline = false

    // ---------- behind it ----------

    @ObservationIgnored private let wires: Wires
    /// Somebody looks around with an example (Example.swift)
    var isExample: Bool { wires.isExample }
    @ObservationIgnored private var every: [String: Computer] = [:]
    @ObservationIgnored private(set) var topics: [Topic] = []
    @ObservationIgnored private var byKey: [String: Topic] = [:]
    @ObservationIgnored private var counted = 0
    @ObservationIgnored private var chatTopics: [String: ChatTopic] = [:]
    @ObservationIgnored private var watched: [Watched: Int] = [:]
    // Which computers were asked for a list since a screen of it was opened, and what they gave
    @ObservationIgnored private var askedFor: [Watched: Set<String>] = [:]
    private var hasProjects: [String: [Project]] = [:]
    @ObservationIgnored private var hasWorkflows: [String: [Workflow]] = [:]

    @ObservationIgnored private var one: (any Wire)?
    @ObservationIgnored private var ear: Ear?
    @ObservationIgnored private var turned = 0
    @ObservationIgnored private var hidden = true
    /// The person has the app open, and it wasn't only woken for a moment (`briefly`), and for how much it is awake then
    @ObservationIgnored private(set) var isInFront = false
    @ObservationIgnored private var errands = 0
    /// How long the last wait was before a new link
    @ObservationIgnored private var again = 0
    @ObservationIgnored private var entered = ""
    @ObservationIgnored private var names: [String]?
    @ObservationIgnored private var follows = false
    @ObservationIgnored private var path: NWPathMonitor?
    @ObservationIgnored private var memory: (any DispatchSourceMemoryPressure)?
    /// Rings at everything that is new of the connection or of the copies
    @ObservationIgnored let bell = Bell()

    /// Every new conversation with a computer (`account.meets` on the page), and which notifications still hold, says the workspace
    /// (`account.holds`): for Notify
    @ObservationIgnored var meets: ((Computer) -> Void)?
    @ObservationIgnored var holds: (([String]) -> Void)?
    /// Every new connection to the workspace, and that this phone was removed, after which there is none: for the sign-in, which nothing here knows of
    @ObservationIgnored var enters: (() -> Void)?

    init(folder: URL, wires: Wires = Wires()) {
        self.wires = wires
        keep = Keep(folder)
        outbox = Outbox(keep.typed)
        notes = Notes(keep.typed)
        parcels = Parcels(folder.appending(path: "parcels"), keep.typed, wires.carrier(), wires.handed())
        account.phone = self
        asks.phone = self
        outbox.phone = self
        notes.phone = self
        files.phone = self
        // Without a phone they do nothing: an example doesn't ring, and what the app itself has there stays
        if !isExample { (notify.phone, lockScreen.phone) = (self, self) }
        parcels.phone = self
        parcels.read()
    }

    #if DEBUG
    /// For Phone.sample: these computers, without a link. `away`: those that are off, since when
    func enter(_ mine: Joined, _ away: [String: Date]) {
        account.know(mine)
        (account.barred, account.reached) = (nil, true)
        enroll(mine.computers)
        for c in computers {
            (c.here, c.since) = (away[c.id] == nil, away[c.id])
            c.be(c.here ? .live : .away, c.here ? nil : .off)
        }
    }
    #endif

    // ---------- the computers ----------

    private func at(_ id: String, _ name: String = "") -> Computer {
        let c = every[id] ?? Computer(id, self)
        every[id] = c
        if c.name.isEmpty, !name.isEmpty { c.name = name }
        return c
    }

    /// The computer that a chat, a project, a file is on
    func whose(_ id: String?) -> Computer { at(Far.placeOf(id)) }
    func whose(_ device: Device) -> Computer { at(device.id, device.name) }

    /// One that is on, for what any of them can do; else one that isn't
    var any: Computer { computers.first { $0.live } ?? computers.first ?? at("") }

    // Which computers there are, by the list of the person's devices. One that isn't on it any more takes along what it had shown here; what the
    // person wrote for it stays, and says so.
    private func enroll(_ all: [Device]) {
        let come = all.map { d in
            let c = at(d.id)
            if c.name != d.name { c.name = d.name }
            return c
        }.filter { !$0.listed }
        come.forEach { $0.enter() }
        let left = computers.filter { c in !all.contains { $0.id == c.id } }
        let now = computers.filter { c in !left.contains { $0 === c } } + come
        if now.map(\.id) != computers.map(\.id) { computers = now }
        come.forEach { c in
            c.be(.connecting)
            topics.forEach { if $0.of === c { $0.error = nil } }
        }
        for c in left {
            c.here = false
            c.lose()
            c.be(.gone)
            for t in topics where t.of === c {
                t.forget()
                t.fail(gone(c))
            }
        }
        for what in Watched.allCases where watched[what, default: 0] > 0 { follow(what) }
        let ids = all.map(\.id)
        if names == ids { return }
        names = ids
        files.cloud.only(ids)
        keep.only(ids)
        for id in hasProjects.keys where !ids.contains(id) { hasProjects[id] = nil }
        for id in hasWorkflows.keys where !ids.contains(id) { hasWorkflows[id] = nil }
        for c in computers {
            hasProjects[c.id] = keep.told("projects@\(c.id)")?.list?.compactMap(Project.init)
            hasWorkflows[c.id] = keep.told("workflows@\(c.id)")?.list?.compactMap(Workflow.init)
        }
        listed()
        Watched.allCases.forEach(gather)
    }

    private func gone(_ c: Computer) -> Refused { Refused(code: "gone", words: c.name.isEmpty ? "" : W.notYours(c.name)) }

    /// Something is new of the connection.
    func changed() {
        look()
        bell.ring()
    }

    // ---------- the link ----------

    /// The app is in front again, or was opened.
    func wake() async {
        isInFront = true
        await wakes()
    }

    private func wakes() async {
        hidden = false
        one?.inFront(true)
        listen()
        readAgain()
        await beginAnew()
        parcels.takeIn()
        if computers.contains(where: { $0.heard.map { keep.old($0.timeIntervalSince1970 * 1000) } ?? false }) { // it lay in the background too long to show again
            keep.sweep()
            topics.forEach { $0.forget() }
        }
        if one != nil, account.live { return }
        // Their timers ended with `sleep`
        for c in waiting where one == nil || !c.off {
            c.why = nil
            c.be(c.state)
        }
        await connect()
    }

    /// The app is behind others, and something has to be said that can't wait until it is opened: the link is there for as long as `act` takes. Several at once
    /// share it. When the workspace isn't reached in time `act` is called all the same, and hears it from whatever it asks. An iPhone calls it within
    /// `beginBackgroundTask`.
    func briefly(within most: Duration = .seconds(15), _ act: () async -> Void) async {
        errands += 1
        if !isInFront { await wakes() }
        let until = ContinuousClock.now + most
        while account.room == nil, account.barred == nil, .now < until, !Task.isCancelled { await bell.next(within: ContinuousClock.now.duration(to: until)) }
        await act()
        errands -= 1
        if errands == 0, !isInFront { await sleep() }
    }

    // The keys lie in the Keychain, which outlives the app: deleted and installed again, it begins without them. While its folder can't be read nothing says
    // that it is new here, and nothing is taken away. The mark comes first: written last, with the storage full it would never get there, and every wake would
    // take the connection away again. Rare and left so: one that was paired while the storage was full is forgotten once, when there is room again.
    private func beginAnew() async {
        guard keep.isNew == true, keep.mark() else { return }
        for its in await wires.joined() { await wires.forget(its.id) }
        notify.forget()
        lockScreen.forget()
        await forget()
    }

    /// What the person typed, should the app have begun before the phone was unlocked
    func readAgain() {
        guard keep.readAgain() else { return }
        outbox.read()
        notes.read()
        parcels.read()
    }

    private var waiting: [Computer] { computers.filter { $0.state == .connecting || $0.state == .away } }

    private func listen() {
        if path != nil || isExample { return }
        let path = NWPathMonitor()
        self.path = path
        path.pathUpdateHandler = { its in
            let offline = its.status == .unsatisfied
            Task { @MainActor in self.turn(offline: offline) }
        }
        path.start(queue: .main)
        let memory = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        memory.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.lighten() } }
        memory.activate()
        self.memory = memory
    }

    /// The system needs memory, and may end the app next: what isn't on the disk yet is written, and pictures and the chats that nobody looks at are read from
    /// there again when somebody does.
    func lighten() {
        files.lighten()
        topics.forEach { if $0.chat != nil, $0.used == 0 { $0.lighten() } else { $0.rest() } }
    }

    private func turn(offline: Bool) {
        if isOffline == offline { return }
        isOffline = offline
        for c in waiting {
            if !offline { c.why = nil }
            c.be(c.state)
        }
    }

    private func connect() async {
        if one != nil || hidden { return }
        turned += 1
        let turn = turned
        let all = await wires.joined()
        if turn != turned || one != nil || hidden { return }
        let mine = all.first { $0.id == keep.typed["account"]?.string } ?? all.max { $0.used < $1.used }
        account.know(mine)
        guard let mine else { return stands(.none) }
        keep.typed.set("account", .string(mine.id))
        outbox.changed()
        if mine.again { return stands(.again) }
        enter(nil)
        account.barred = nil
        enroll(mine.computers)
        computers.forEach { if $0.state != .connecting { $0.be(.connecting) } }
        // What waits is known at every moment, for the badge
        if !follows { watch(.inbox) }
        follows = true
        asks.follow()
        let ear = Ear { [weak self] in self?.computers.contains { !$0.asked.isEmpty || !$0.wanted.isEmpty } == true }
        self.ear = ear
        one = wires.connect(mine.id, ear)
        Task { for await e in ear.events { if turn == turned { await hear(e, turn) } } }
    }

    private func stands(_ why: Account.Barred) {
        account.barred = why
        changed()
    }

    private func hear(_ e: Ear.Event, _ turn: Int) async {
        switch e {
        case .opened(let id): greet(at(id))
        case .ended(let id): over(at(id))
        case .came(.bytes(let b), let id): at(id).piece(b)
        case .came(.text(let t), let id):
            // What is long is read behind the main actor, and what comes after it waits for it
            let m = t.utf8.count > 8000 ? await Self.read(t, of: id) : Self.message(t, of: id)
            if turn == turned, let m { hear(at(id), m) }
        case .room(let room): enter(room)
        case .news(let m): workspaceSays(m)
        case .turned(.away, _): computers.forEach { $0.be(.away) }
        case .turned(.over, let error):
            one = nil
            if error?.code == "removed" { return removed() }
            computers.forEach { $0.lose() }
            if hidden { return }
            computers.forEach { $0.be(.away) }
            // The other side has ended it, and a link that is over doesn't try again by itself.
            again = min(again > 0 ? again * 2 : 2000, 30000)
            let wait = again
            Task {
                try? await Task.sleep(for: .milliseconds(wait))
                if turn == turned { await connect() }
            }
        case .turned: break
        }
    }

    private nonisolated static func message(_ text: String, of computer: String) -> Message? { Message(text).map { Far.message(computer, $0) } }
    @concurrent private nonisolated static func read(_ text: String, of computer: String) async -> Message? { message(text, of: computer) }

    func send(_ message: JSON, to c: Computer) { try? one?.send(.text(message.text), to: c.id) }

    // What the workspace says of the computers and of what this phone may read. Of one that is off the copies are read.
    private func enter(_ room: Room?) {
        account.room = room
        if account.reached != (room != nil) { account.reached = room != nil }
        notify.looks()
        lockScreen.looks()
        guard let room else { return computers.forEach { $0.here = false } }
        let anew = entered != room.session
        files.cloud.enter(room, anew: anew)
        entered = room.session
        if anew { enters?() }
        account.may(rightsOf(room.rights))
        enroll(room.computers.map { Device(id: $0.id, name: $0.name) })
        asks.follow()
        parcels.go()
        for p in room.computers {
            let c = at(p.id)
            let was = c.here
            if c.here != p.here { c.here = p.here }
            let since = p.here ? nil : p.since
            if c.since != since { c.since = since }
            if c.damaged { c.damaged = false }
            if !p.here {
                if !c.off || c.why != .off { c.be(.away, .off) }
                c.follow()
            } else if !was, !c.live {
                c.why = nil
                c.be(.connecting)
            }
        }
        changed()
    }

    // A new conversation: what was asked in the one before gets no answer any more, and nothing is asked until `hello` is back.
    private func greet(_ c: Computer) {
        over(c)
        c.say(["t": "hello", "v": 1, "client": .string("iphone-app \(VERSION)")])
    }

    private func over(_ c: Computer) {
        c.lose()
        if c.live { c.be(.connecting) }
    }

    /// The app isn't in front any more: it has no link and no timers then. Comes back when all is on the disk and the link is closed; what is on its way
    /// gets ten seconds to be answered, so an iPhone calls it within `beginBackgroundTask`.
    func sleep() async {
        isInFront = false
        if errands > 0 { return } // the last of them comes back here
        lockScreen.rests()
        hidden = true
        one?.inFront(false)
        computers.forEach { c in
            if let heard = c.heard { keep.tell("heard@\(c.id)", .number(heard.timeIntervalSince1970 * 1000), at: heard.timeIntervalSince1970 * 1000) }
            c.rest()
        }
        topics.forEach { if $0.used > 0 { $0.save() } else { $0.rest() } }
        if let closing = one {
            let until = Date.now + (parcels.isBusy ? 25 : 10)
            while hidden, one === closing, parcels.isBusy || computers.contains(where: { !$0.asked.isEmpty }), .now < until { try? await Task.sleep(for: .milliseconds(100)) }
            if hidden, one === closing {
                turned += 1
                one = nil
                computers.forEach { $0.lose() }
                closing.close()
            }
        } else { turned += 1 }
        if hidden { parcels.leave() }
        await keep.seen.settled()
    }

    // Nothing the computers had shown is known here any more.
    private func clear() {
        computers.forEach { $0.lose() }
        enroll([])
        files.cloud.enter(nil, anew: true)
        topics.forEach { $0.forget() }
        files.forget()
        keep.clear()
        parcels.handed?.to = nil
        notify.forget()
        lockScreen.forget()
    }

    // This phone isn't one of the person's devices any more: what the computers had shown here goes, what the person typed stays.
    private func removed() {
        keep.typed.set("removed", account.known.map { .string($0.id) })
        stands(.removed)
        clear()
        enters?()
    }

    /// The person disconnects this phone, also with nobody there to hear it: those who ring it have a few seconds for that, and then nothing stays.
    func disconnect() async {
        let id = account.known?.id
        async let gone: () = lockScreen.leaves()
        if notify.state == .on { await notify.turnOff() }
        await gone
        // Pressed twice, it is over by now, and this phone may be connected to other computers
        if account.known?.id == id { await forget() }
    }

    /// Nothing the computers had shown stays, nor what was written for them.
    func forget() async {
        guard let id = account.known?.id else { return }
        turned += 1
        one?.close()
        one = nil
        await wires.forget(id)
        stands(.none)
        clear()
        let others = outbox.others(than: id)
        for k in keep.typed.keys("") where k != "keep" { keep.typed.set(k, nil) }
        parcels.forget()
        outbox.put(others)
        notes.forget()
        await connect() // there may be another one
    }

    /// What stands beside a code in a link: the computer's name
    func readCode(_ text: String) -> String? { Link.readCode(text) }
    /// The link of the computer that shows this number, to pair with. Each call is one of the few tries it has. Throws `LinkError`.
    func linkFor(number: String) async throws -> String { try await Link.linkFor(number: number) }

    /// The computers this phone is connected to already. A code that comes then is asked about before it is used: it could be a link from anywhere,
    /// and lead to somebody else's computer.
    func already() async -> [Device] {
        let all = await wires.joined()
        guard let mine = all.first(where: { $0.id == keep.typed["account"]?.string }) ?? all.first, mine.id != keep.typed["removed"]?.string else { return [] }
        return mine.computers
    }

    /// Throws `LinkError`. After it, `wake()`.
    func pair(_ code: String, name: String) async throws {
        let id = try await wires.pair(code, name).id
        let before = keep.typed["account"]?.string
        keep.typed.set("account", .string(id))
        keep.typed.set("removed", nil)
        // What the other ones had shown doesn't belong here
        if let before, before != id { clear() }
        outbox.changed()
        turned += 1
        one?.close()
        one = nil
    }

    private func hear(_ c: Computer, _ m: Message) {
        c.heard = .now
        switch m {
        case .hello(let h):
            guard h.v == 1 else {
                c.lose()
                return c.be(h.v > 1 ? .newer : .older)
            }
            again = 0
            c.files = [:]
            c.takes = h.files
            c.be(.live)
            c.follow()
            outbox.flush(c)
            meets?(c)
            lockScreen.meets(c)
        case .done(let id, let ok, let error):
            guard let a = c.asked.removeValue(forKey: id) else { return }
            if error == nil, let its = Answers.answer(a.what, ok) { a.back.resume(returning: Far.given(c.id, a.what, its)) } else { a.back.resume(throwing: error ?? Refused(code: "failed")) }
        case .now(let id, _, _), .change(let id, _, _, _), .text(let id, _, _, _, _): topic(id, c)?.hear(m)
        case .error(let id, let why):
            guard let id else { return }
            if let t = topic(id, c) { t.fail(why) } else { c.lost(Far.far(c.id, id), why) }
        }
    }

    private func topic(_ id: String, _ c: Computer) -> Topic? { topics.first { $0.id == id && $0.of === c } }

    private func workspaceSays(_ m: JSON) {
        switch News(m) {
        case .holds(let rings): holds?(rings)
        case .file(let file, let up, let pieces): files.cloud.up(file, up, pieces)
        case nil: break
        }
    }

    // ---------- asking ----------

    /// A command that needs the connection now (Rename, Pin, Archive, a secret answer): it isn't kept. What the person writes, approves or
    /// answers goes through `outbox.put`. `of`: the computer it is for, when nothing in the command says it. Throws `Refused`: `lost` also when no answer
    /// comes in time, since a connection can seem to be there for half a minute when it isn't, and somebody has pressed a button.
    @discardableResult
    func ask(_ what: String, _ with: JSON? = nil, of c: Computer? = nil) async throws -> JSON {
        let c = c ?? at(Far.placeIn(with)), id = UUID().uuidString.lowercased()
        let limit = Task {
            try await Task.sleep(for: Self.answersIn)
            c.asked.removeValue(forKey: id)?.back.resume(throwing: Refused(code: "lost"))
        }
        defer { limit.cancel() }
        return try await ask(what, with, of: c, id: id)
    }
    /// A trial has less time.
    static var answersIn = Duration.seconds(20)

    /// Without an end: for what may take a computer long, or is asked again
    func ask(_ what: String, _ with: JSON?, of c: Computer, id: String) async throws -> JSON {
        guard c.live else { throw Refused(code: "away") }
        return try await withCheckedThrowingContinuation { back in
            c.asked[id] = (what, back)
            c.say(["t": "do", "id": .string(id), "what": .string(what), "with": Far.asked(with)])
        }
    }

    /// The computer a command is for, by what it names
    func whose(command with: JSON) -> Computer { at(Far.placeIn(with)) }

    /// A command for the workspace itself, which it can read: where this phone is rung.
    @discardableResult
    func askWorkspace(_ what: String, _ with: JSON? = nil) async throws -> JSON {
        guard let room = account.room else { throw Refused(code: "away") }
        do {
            guard let its = Answers.answer(what, try await room.ask(what, with)) else { throw Refused(code: "failed") }
            return its
        } catch let e as LinkError { throw Refused(code: e.code, words: e.words) }
    }

    // ---------- watching ----------

    /// One chat: what was said in it, its workflow, its question. The same object each time.
    func chat(_ id: String) -> ChatTopic {
        if let its = chatTopics[id] { return its }
        let its = ChatTopic(id: id)
        chatTopics[id] = its
        return its
    }

    func watch(chat id: String) { begin(topic(chat: id)) }
    func unwatch(chat id: String) { byKey["chat:\(id)"].map(end) }

    /// A list from every computer
    func watch(_ what: Watched) {
        watched[what, default: 0] += 1
        askedFor[what] = []
        if watched[what] == 1 || what == .projects || what == .workflows { follow(what) }
    }

    func unwatch(_ what: Watched) {
        guard let count = watched[what], count > 0 else { return }
        watched[what] = count - 1
        if count == 1 { topics.forEach { if $0.list == what, $0.used > 0 { end($0) } } }
    }

    private func follow(_ what: Watched) {
        if what == .projects || what == .workflows { return look() }
        for t in topics where t.list == what && t.used > 0 && !t.of.listed { end(t) }
        for c in computers {
            let t = topic(what, c.id)
            if t.used == 0 { begin(t) }
        }
    }

    private func topic(_ key: String, _ of: Computer, _ what: String, _ with: JSON, list: Watched? = nil, chat: ChatTopic? = nil) -> Topic {
        if let t = byKey[key] { return t }
        counted += 1
        let t = Topic(key, of, what, with, id: "w\(counted)", list: list, chat: chat, self)
        byKey[key] = t
        topics.append(t)
        return t
    }

    func topic(_ what: Watched, _ computer: String) -> Topic { topic("\(what.rawValue)@\(computer)", at(computer), what.rawValue, [:], list: what) }
    func topic(chat id: String) -> Topic { topic("chat:\(id)", whose(id), "chat", ["chat": .string(Far.bare(id))], chat: chat(id)) }

    private func begin(_ t: Topic) {
        let of = t.of
        if !of.listed, names != nil { t.fail(gone(of)) }
        t.used += 1
        guard t.used == 1 else { return }
        t.load()
        if !of.live { if of.off { Task { await t.read() } } }
        else if of.later != nil { of.later!.append(t) }
        else { t.ask() }
    }

    private func end(_ t: Topic) {
        guard t.used > 0 else { return }
        t.used -= 1
        if t.used > 0 { return }
        if t.of.live { t.of.say(["t": "unwatch", "id": .string(t.id)]) }
        t.rest()
    }

    /// A list of one computer has something new: all that it shows is put together again, and only what is different is set.
    func gather(_ what: Watched) {
        if what == .files || what == .projects { return sort() }
        let had = computers.compactMap { byKey["\(what.rawValue)@\($0.id)"]?.state }
        let items = had.flatMap(\.items)
        if what != .workflows { knows(what, !had.isEmpty) }
        switch what {
        case .inbox: recount()
        case .asks: asks.take(items.asked)
        case .machine: put(\.machines, items.machines)
        case .chats:
            gathers?.cancel()
            (gathers, gathered) = (nil, .now)
            let all = items.chats
            put(\.chats, all.newest(by: \.last))
            put(\.working, all.filter { $0.state == .working }.newest(by: \.since))
            put(\.projects, items.projects)
            group()
        case .workflows: put(\.workflows, computers.flatMap { hasWorkflows[$0.id] ?? [] })
        case .files, .projects: break
        }
    }

    /// The chats are put together anew at most this often: each tool that an agent starts changes the list, and there can be thousands. A trial has less time.
    static var pace = Duration.seconds(1)

    /// The same when only some of its things have changed. A change that comes alone is there at once; those that come after it are gathered.
    func gatherSoon(_ what: Watched) {
        guard what == .chats, let last = gathered, last + Self.pace > .now else { return gather(what) }
        if gathers != nil { return }
        gathers = Task {
            guard (try? await Task.sleep(until: last + Self.pace)) != nil else { return }
            gather(what)
        }
    }

    private func knows(_ what: Watched, _ yes: Bool) { if known.contains(what) != yes { if yes { known.insert(what) } else { known.remove(what) } } }

    /// More files than this are gone through behind the main actor. A project can have tens of thousands, and an agent writes new ones all the time.
    static var few = 1000

    /// Finds out anew where every file belongs. While that is done behind the main actor the views keep what they had, and what comes meanwhile is
    /// in the next, so it is never done twice at once.
    private func sort() {
        sorted += 1
        if disk.reduce(0, { $0 + $1.count }) <= Self.few { return take(Folders(disk, listed: given, open: opened)) }
        if sorting { return }
        sorting = true
        Task {
            var made = 0
            while made != sorted {
                made = sorted
                let its = await Folders.made(disk, listed: given, open: opened)
                if made == sorted { take(its) }
            }
            sorting = false
        }
    }

    /// What each computer has said of its files, and the projects it gave
    private var disk: [[Item]] { computers.compactMap { byKey["files@\($0.id)"]?.state?.items } }
    private var given: [Project] { computers.flatMap { hasProjects[$0.id] ?? [] } }

    private func take(_ its: Folders) {
        if folders != its { folders = its }
        inside = [:]
        if disk.isEmpty { opened = [] }
        knows(.files, !disk.isEmpty)
        group()
    }

    private func put<T: Equatable>(_ at: ReferenceWritableKeyPath<Phone, T>, _ v: T) { if self[keyPath: at] != v { self[keyPath: at] = v } }

    /// What waits, after a change of it, of what was answered here, or of the reviews
    func recount() {
        let all = computers.compactMap { byKey["inbox@\($0.id)"]?.state }.flatMap(\.items)
        put(\.inbox, all.waiting().filter { !outbox.has($0) && !asks.has($0) })
        notify.counts()
    }

    // ---------- projects and workflows (state.js, lists.js) ----------

    private func group() {
        var of = Dictionary(projects.map { ($0.id, [Chat]()) }) { a, _ in a }
        for c in chats { if let p = folders.project(of: c, projects), of[p] != nil { of[p]!.append(c) } }
        put(\.inProject, of)
    }

    /// The chats of a project, the newest first: those it holds, by folder as on its computer
    func chats(in project: String) -> [Chat] { inProject[project] ?? [] }

    /// The project's folder on its computer
    func folder(of project: String) -> String? { folders.project[project] ?? inProject[project]?.first.flatMap { folders.chat[$0.id] } }

    /// The files in a project's folder, each with its path from there. Nothing (`nil`) while no computer has listed its files, and for a moment the first
    /// time there are many.
    func files(in project: String) -> [ProjectFile]? {
        guard known.contains(.files) else { return nil }
        let folder = folder(of: project) ?? ""
        if let its = folders.open[folder] ?? inside[folder] { return its }
        let isNew = opened.insert(folder).inserted
        if let its = folders.inside(folder, most: Self.few) {
            inside[folder] = its
            return its
        }
        if isNew { Task { sort() } } // a view may be asking, which can't be told anything now
        return nil
    }

    /// The projects a new chat on this computer may go to; those of its chats while it hasn't answered `project.list`
    func projects(of c: Computer) -> [Project] { hasProjects[c.id] ?? projects.filter { Far.placeOf($0.id) == c.id } }

    func workflows(of c: Computer) -> [Workflow] { workflows.filter { Far.placeOf($0.id) == c.id } }

    /// The agents a new chat on this computer may be given, each with the id `chat.new` takes and its name with where it runs
    func agents(of c: Computer) -> [Choice] { Agents.of(machines.first { Far.placeOf($0.id) == c.id }, place: c.id) }

    /// The chats a workflow was run in, the newest first: a chat's `workflow.from` is the workflow's id after `own:` or `built-in:`, as the desktop's
    /// view of a workflow lists its runs
    func runs(of workflow: String) -> [Chat] {
        let (place, id) = (Far.placeOf(workflow), Far.bare(workflow))
        let name = ["own:", "built-in:"].first(where: id.hasPrefix).map { String(id.dropFirst($0.count)) } ?? id
        return chats.filter { $0.workflow?.from == name && !name.isEmpty && Far.placeOf($0.id) == place }
    }

    // A computer's projects with their folders and its workflows are asked for each time a screen of them is opened or finds that computer live again.
    // What it gave last time shows at once.
    private func look() {
        for (what, command, key) in [(Watched.projects, "project.list", "projects"), (.workflows, "workflow.list", "workflows")] where watched[what, default: 0] > 0 {
            for c in computers {
                if !c.live { askedFor[what]?.remove(c.id) }
                else if askedFor[what, default: []].insert(c.id).inserted {
                    Task {
                        guard let its = try? await ask(command, [:], of: c)[key] else { return _ = askedFor[what]?.remove(c.id) }
                        keep.tell("\(key)@\(c.id)", its)
                        take(its, what, c.id)
                    }
                }
            }
        }
    }

    func take(_ its: JSON?, _ what: Watched, _ computer: String) {
        if what == .projects {
            let all = its?.list?.compactMap(Project.init)
            if hasProjects[computer] == all { return }
            hasProjects[computer] = all
        } else { hasWorkflows[computer] = its?.list?.compactMap(Workflow.init) }
        listed()
    }

    private func listed() {
        for (id, all) in hasProjects where all.isEmpty { hasProjects[id] = nil }
        gather(.projects)
        gather(.workflows)
    }

    /// With their computer off: what is under review in these chats, which are all on one, so that their pictures and films open from the cloud. A
    /// chat that is watched and the Inbox say it by themselves; a project's screen calls it.
    func about(_ chats: [String]) { files.about(chats) }

    /// What the person typed and no computer has, for the screen that says that this phone was removed
    var unsent: [String] {
        let sent = outbox.every.flatMap { e in e.with["notes"]?.list.map { $0.map { $0["words"]?.string ?? "" } } ?? [e.with["words"]?.string ?? ""] }
        let drafts = keep.typed.keys("draft:").sorted().map { keep.typed[$0]?.string ?? "" }
        return (sent + notes.words + drafts).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
}

/// How the phone gets to its computers: by the link, or by a pretended one in a trial.
struct Wires {
    var joined: () async -> [Joined] = { await Link.joined() }
    var forget: (String) async -> Void = { await Link.forget($0) }
    var pair: (_ code: String, _ name: String) async throws -> Joined = { try await Link.pair($0, name: $1) }
    var connect: (_ workspace: String, _ listener: any LinkListener) -> any Wire = { Link(workspace: $0, listener: $1) }
    /// Who puts photos and files up, and the folder of the share sheet. The app has each once, so an example has neither
    var carrier: () -> (any Carries)? = { Carrier.shared }
    var handed: () -> Handed? = { Handed.shared }
    var isExample = false
}

protocol Wire: AnyObject {
    func send(_ frame: Frame, to computer: String) throws
    func close()
    /// Whether the app is in front: only then does the link look whether its other end is still there
    func inFront(_ yes: Bool)
}
extension Wire {
    func inFront(_ yes: Bool) {} // a pretended one is always there
}

extension Link: Wire {}

/// Hears one link. All that it says is taken one after the other, in the order it came.
private final class Ear: LinkListener {
    enum Event {
        case opened(String), ended(String), came(Frame, String), turned(LinkState, LinkError?), room(Room?), news(JSON)
    }

    let events: AsyncStream<Event>
    private let say: AsyncStream<Event>.Continuation
    private let asks: () -> Bool

    /// `asks`: whether something is under way to a computer or from it
    init(_ asks: @escaping () -> Bool) {
        self.asks = asks
        (events, say) = AsyncStream.makeStream()
    }
    deinit { say.finish() }

    func opened(_ computer: String) { say.yield(.opened(computer)) }
    func ended(_ computer: String) { say.yield(.ended(computer)) }
    func came(_ frame: Frame, from computer: String) { say.yield(.came(frame, computer)) }
    func turned(_ state: LinkState, _ error: LinkError?) { say.yield(.turned(state, error)) }
    func room(_ room: Room?) { say.yield(.room(room)) }
    func news(_ message: JSON) { say.yield(.news(message)) }
    var waits: Bool { asks() }
}

/// Wakes whoever waits for something new.
final class Bell {
    private var waiting: [Int: CheckedContinuation<Void, Never>] = [:]
    private var count = 0
    /// How often it has rung
    private(set) var rings = 0

    func ring() {
        rings += 1
        let all = waiting
        waiting = [:]
        all.values.forEach { $0.resume() }
    }

    /// Comes back at the next ring, when `within` is over, or when the task is.
    func next(within: Duration? = nil) async {
        count += 1
        let mine = count
        let timer = within.map { wait in
            Task {
                try? await Task.sleep(for: wait)
                stop(mine)
            }
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { back in
                if Task.isCancelled { back.resume() } else { waiting[mine] = back }
            }
        } onCancel: {
            Task { @MainActor in self.stop(mine) }
        }
        timer?.cancel()
    }

    private func stop(_ which: Int) { waiting.removeValue(forKey: which)?.resume() }
}

/// The person's devices together, which this phone is one of
@Observable
final class Account {
    /// What keeps this phone from all of them. `none`: it isn't connected · `again`: it has to be once more · `removed`
    nonisolated enum Barred: Sendable { case none, again, removed }
    nonisolated enum State: Sendable { case none, again, removed, live, connecting, away, newer, older }

    @ObservationIgnored fileprivate(set) weak var phone: Phone?
    /// Nothing until the phone knows: it is opening
    fileprivate(set) var barred: Barred?
    /// What this phone keeps of it
    private(set) var known: Joined?
    /// The workspace, while this phone reaches it
    @ObservationIgnored fileprivate(set) var room: Room?
    fileprivate(set) var reached = false

    /// How it is with the computers together: it is live as soon as one is
    var state: State {
        switch barred {
        case Barred.none?: return .none
        case .again?: return .again
        case .removed?: return .removed
        case nil:
            let all = phone?.computers.map(\.state) ?? []
            return all.contains(.live) ? .live : all.contains(.connecting) ? .connecting : all.contains(.away) ? .away : all.contains(.newer) ? .newer : all.contains(.older) ? .older : .connecting
        }
    }
    var live: Bool { state == .live }
    /// Whether this phone may answer, or only look
    var may: Bool { known?.rights != "look" }

    fileprivate func know(_ mine: Joined?) {
        known = mine
        known?.rights = mine.map { rightsOf($0.rights) }
    }

    fileprivate func may(_ rights: String) { if known?.rights != rights { known?.rights = rights } }
}
