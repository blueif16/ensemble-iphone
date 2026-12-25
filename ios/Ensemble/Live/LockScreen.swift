import Foundation
import Observation

/// What agents do, on this phone's lock screen and in its Dynamic Island, and what waits, in its widget.
/// Each computer settles what is shown of its own and seals it, the workspace hands it to Apple, and the extension opens it (ios/Live/). Here the phone says
/// where Apple reaches it and how to seal for it, and takes that back.
@Observable
final class LockScreen {
    /// `none`: there is none here · `refused`: in the phone's settings
    nonisolated enum State: Sendable { case none, refused, off, on }

    /// The phone's part in it. A trial puts its own here.
    #if os(iOS)
    @ObservationIgnored static var parts: (any LiveParts)? = AppleLive()
    #else
    @ObservationIgnored static var parts: (any LiveParts)?
    #endif

    @ObservationIgnored weak var phone: Phone? {
        didSet {
            Self.parts?.begin { [weak self] in await self?.hears() }
            if state == .on { Task { _ = await Self.parts?.start() } } // Apple may give another address at any time
        }
    }

    /// Why it doesn't come through
    private(set) var said: String?
    /// The chat that it is offered for just now (Screens/LockOffer.swift)
    private(set) var offer: String?
    private var turns = 0 // `state` is read anew
    @ObservationIgnored private var last: Task<(any Error)?, Never>?
    @ObservationIgnored private var looked = false
    /// The person has put the widget somewhere
    @ObservationIgnored private var stands = false
    /// What the app has written for the widget last, without its time
    @ObservationIgnored private var wrote: [String: WaitsOn] = [:]

    private var folder: LiveFolder? { Self.parts?.folder }
    /// By the account that this phone was connected to last: when Apple wakes the app nothing else is known yet
    private var wanted: Bool { phone?.keep[typed: "lock"].map { $0 == phone?.keep[typed: "account"] } ?? false }

    var state: State {
        _ = turns
        guard phone != nil, let parts = Self.parts, parts.folder != nil else { return .none }
        return !parts.may ? .refused : wanted ? .on : .off
    }

    // ---------- the switch ----------

    func turnOn() async {
        guard let phone, state == .off, let id = phone.keep[typed: "account"] else { return turns += 1 }
        phone.keep[typed: "lock"] = id
        folder?.clear()
        said = why(await inTurn { [self] in
            do { try await tells(settles()) } catch {
                phone.keep[typed: "lock"] = nil
                if !stands { folder?.clear() }
                throw error
            }
            await saysToAll()
        })
    }

    /// At once here: they go from the screen, and what still comes can't be read. The workspace and the computers have a few seconds to hear of it, as with the
    /// notifications. A widget that stands somewhere gets keys of its own.
    func turnOff() async {
        await stops()
        said = why(await inTurn { [self] in
            try await hurries { [self] in
                let its = try await settles()
                async let told: () = saysToAll() // also when the workspace says nothing
                try await tells(its)
                await told
            }
        })
    }

    /// The person disconnects this phone: nobody seals or sends anything for it any more, for its widget neither. `forget` follows.
    func leaves() async {
        guard has != nil else { return }
        await stops()
        _ = await inTurn { [self] in
            try await hurries { [self] in
                async let told: () = saysToAll()
                _ = try? await phone?.askWorkspace("live.off")
                await told
            }
        }
    }

    private func stops() async {
        phone?.keep[typed: "lock"] = nil
        last?.cancel()
        folder?.clear()
        turns += 1
        await Self.parts?.end(nil)
    }

    private func hurries(_ act: @escaping () async throws -> Void) async throws {
        do { try await phone?.notify.within(.seconds(3), act) } catch let e as Refused where e.code == "lost" {}
    }

    /// This phone isn't connected to those who told it any more: nothing of theirs stays on its screen, and what still comes can't be read. All of that is done
    /// here, so nobody has to be reached for it.
    func forget() {
        if phone == nil { return }
        last?.cancel()
        folder?.clear()
        for key in ["lock", "live", "runs", "lockSeen"] { phone?.keep[typed: key] = nil }
        (stands, wrote, said, offer) = (false, [:], nil, nil)
        turns += 1
        Self.parts?.reload()
        Task { await Self.parts?.end(nil) }
    }

    // ---------- offered once ----------

    /// Whether now is the moment for it: the person comes to the pill that says how far this chat's agent is, for the second time while it is at the same thing,
    /// and nothing else wants them. The lock screen would have told them.
    func suits(_ chat: Chat) -> Bool {
        guard let phone, state == .off, phone.keep[typed: "lockAsked"] == nil, phone.waits == 0 else { return false }
        // What is kept of a computer that isn't there yet may be over. While the app sleeps each still stands as it was when the app was put away
        guard phone.isInFront else { return false }
        return phone.computers.first { $0.id == Far.placeOf(chat.id) }?.live == true && phone.keep[typed: "lockSeen"]?.string == Self.work(chat)
    }

    /// It stands there. Whatever comes of it, it isn't asked again: the switch stays where it is
    func offers(_ chat: Chat) {
        offer = chat.id
        phone?.keep[typed: "lockAsked"] = .bool(true)
        phone?.keep[typed: "lockSeen"] = nil
    }
    func offered() { offer = nil }

    private static func work(_ chat: Chat) -> String { "\(chat.id) \(chat.since ?? "")" }

    // ---------- what the others are told ----------

    /// The workspace is reached, or not any more. At each opening: Apple may have given another address, the person may have put the widget somewhere, taken it
    /// away, or changed their mind in the phone's settings.
    func looks() {
        let reached = phone?.account.room != nil
        defer { looked = reached }
        if reached, !looked, Self.parts != nil { Task { await catchesUp() } }
    }

    /// A new conversation with this computer
    func meets(_ c: Computer) {
        if Self.parts != nil { Task { _ = await inTurn { [self] in await says(c) } } }
    }

    // Apple has begun one, given another address or ended one, or the person has. The app may only be awake for that.
    private func hears() async {
        turns += 1
        // Before the phone is unlocked for the first time nobody knows what the person wants
        guard let phone, let parts = Self.parts, !phone.keep.typed.isClosed else { return }
        // It was on its way when the switch went off
        guard state == .on else { return await parts.end(nil) }
        let runs = parts.runs, had = told
        let isNew = parts.address.map { $0 != has?["start"]?.string } == true || runs.contains { $0.address != nil && $0.address != had[$0.run] }
        if isNew || had.keys.contains(where: { run in !runs.contains { $0.run == run } }) { await phone.briefly { await catchesUp() } }
    }

    // What doesn't come through now does at the next opening
    private func catchesUp() async {
        let error = await inTurn { [self] in
            // Without a word from Apple the workspace goes on with the address it has
            do { try await tells(settles()) } catch let e as Refused where e.code == Self.silent {}
            if state == .on { try await tellsRuns() }
        }
        if let e = error as? Refused, ["away", "lost"].contains(e.code) { return }
        said = wanted ? why(error) : nil
    }

    private static let silent = "silent"
    /// What the workspace has of this phone, as far as is known: nothing, or where one is begun
    private var has: JSON? { phone?.keep[typed: "live"] }
    /// The runs that the workspace knows this phone's address of
    private var told: [String: String] { (phone?.keep[typed: "runs"]?.object ?? [:]).compactMapValues(\.string) }

    // Here, before anybody is told: the keys are there as long as the lock screen or the widget needs them. Gives what the workspace is to know; nothing: nothing
    private func settles() async throws -> JSON? {
        guard let phone, let parts = Self.parts, let folder else { throw Refused(code: "away") }
        let widget = try await parts.widget(), isOpen = await parts.isOpen()
        try Task.checkCancellation()
        stands = widget.stands
        let on = state == .on
        guard on || stands else {
            folder.clear()
            return nil
        }
        var keys = folder.keys ?? LiveKeys(), with: JSON = [:]
        (keys.isOpen, keys.days) = (isOpen, days)
        try folder.write(.keys, keys)
        if on { with["start"] = .string(try await phone.notify.within(.seconds(10), or: Self.silent) { await parts.start() }) }
        if let address = widget.address {
            with["widget"] = .string(address)
            with["reads"] = .string(keys.digest)
        }
        return with
    }

    // To the workspace, all of it each time: what isn't named is taken back
    private func tells(_ with: JSON?) async throws {
        guard let phone, let room = phone.account.room else { throw Refused(code: "away") }
        guard let with else {
            guard has != nil else { return }
            try await phone.notify.within { try await phone.askWorkspace("live.off") }
            if state != .on { phone.keep[typed: "live"] = nil }
            return
        }
        // Also when no answer comes it may have been heard
        phone.keep[typed: "live"] = ["start": with["start"]]
        try await phone.notify.within { try await phone.askWorkspace("live.on", with) }
        guard let folder, var keys = folder.keys else { return } // thrown away meanwhile
        keys.asks = with["reads"] == nil ? nil : room.service.appending(path: "v1/w/\(room.workspace)/waits")
        try folder.write(.keys, keys)
        if stands { Self.parts?.reload() }
    }

    // Where each of them is reached, and which are gone
    private func tellsRuns() async throws {
        guard let phone, let parts = Self.parts else { return }
        let runs = parts.runs, at = Dictionary(runs.compactMap { one in one.address.map { (one.run, $0) } }) { $1 }
        let gone = told.keys.filter { run in !runs.contains { $0.run == run } }
        if at.isEmpty, gone.isEmpty { return }
        let with: JSON = ["at": .object(at.mapValues(JSON.string)), "gone": .list(gone.map(JSON.string))]
        let its = try await phone.notify.within { try await phone.askWorkspace("live.runs", with) }
        try Task.checkCancellation()
        let over = its["over"]?.list?.compactMap(\.string) ?? []
        phone.keep[typed: "runs"] = over.count == at.count ? nil : .object(at.filter { !over.contains($0.key) }.mapValues(JSON.string))
        await parts.end(over)
    }

    // All of them at once: one that says nothing keeps no other from hearing it
    private func saysToAll() async {
        let all = (phone?.computers ?? []).map { c in Task { await says(c) } }
        for one in all { await one.value }
    }

    // How a computer seals for this phone, or that it doesn't. One that doesn't hear it now hears it when it is there again, and an older one doesn't know what
    // this is.
    private func says(_ c: Computer) async {
        let keys = folder?.keys
        let with: JSON = keys.map { ["key": .string($0.key.b64), "runs": .bool(state == .on), "waits": .bool(stands)] } ?? [:]
        _ = try? await phone?.ask(keys == nil ? "live.off" : "live.on", with, of: c)
    }

    // One after the other, so that the look at an opening and a tap on the switch don't cross. Whoever cancels the last one cancels all that wait before it
    private func inTurn(_ act: @escaping () async throws -> Void) async -> (any Error)? {
        let before = last
        let now = Task { () -> (any Error)? in
            await withTaskCancellationHandler { _ = await before?.value } onCancel: { before?.cancel() }
            do {
                try Task.checkCancellation()
                try await act()
                return nil
            } catch { return error }
        }
        last = now
        defer { turns += 1 }
        return await now.value
    }

    private func why(_ error: (any Error)?) -> String? {
        guard let error, !(error is CancellationError) else { return nil }
        guard let e = error as? Refused else { return W.failed }
        return ["away", "lost"].contains(e.code) ? W.notifyNeeds : e.words.isEmpty ? W.failed : e.words
    }

    // ---------- the widget ----------

    // How long what the computers showed stays on this phone; none: nothing of it does
    private var days: Int { phone?.keep.none == false ? phone?.keep.days ?? 0 : 0 }

    /// The app leaves the front: the widget shows what it knew last. What the person has answered here is over for them, also while the answer waits to go out.
    func rests() {
        // One agent at work is what the pill says how far it is
        if let phone, phone.keep[typed: "lockAsked"] == nil { phone.keep[typed: "lockSeen"] = phone.working.count == 1 ? .string(Self.work(phone.working[0])) : nil }
        guard stands, let phone, let folder, var keys = folder.keys else { return }
        if keys.days != days {
            keys.days = days
            try? folder.write(.keys, keys)
            if days == 0 { for file in [LiveFolder.File.service, .app, .picture] { folder.remove(file) } }
        }
        var all = Dictionary(((folder.read(.app) as WaitsKept?)?.waits ?? []).map { ($0.computer, $0) }) { $1 }.filter { id, _ in phone.computers.contains { $0.id == id } }
        let had = wrote
        for c in phone.computers where phone.topic(.inbox, c.id).state != nil {
            var its = waits(on: c, phone)
            all[c.id] = keys.seal(its, .waits, c.id).map { WaitsKept.One(computer: c.id, sealed: $0) }
            its.at = 0
            wrote[c.id] = its
        }
        try? folder.write(.app, WaitsKept(waits: Array(all.values), at: Date.now.timeIntervalSince1970))
        // Each time counts for iOS, which allows a widget only so many a day
        if wrote != had { Self.parts?.reload() }
    }

    private func waits(on c: Computer, _ phone: Phone) -> WaitsOn {
        let asked = phone.asks.list.filter { Far.placeOf($0.id) == c.id }, inbox = phone.inbox.filter { Far.placeOf($0.id) == c.id }
        let at = c.live ? Date.now : c.heard ?? .distantPast
        var its = WaitsOn(waits: asked.count + inbox.count, at: at.timeIntervalSince1970)
        if days == 0 { return its }
        // As the Inbox has them: a review comes first
        if let x = asked.first {
            let name = URL(filePath: x.msg.path).lastPathComponent
            its.newest = .init(title: phone.chats.first { $0.id == x.msg.thread_id }?.title ?? name, words: x.msg.why.isEmpty ? W.ready(name) : x.msg.why, open: Way.review(x.id).text)
        } else if let x = inbox.first {
            let way = x.chat.map { chat in x.kind == .step ? x.step.map { Way.step(chat: chat, step: $0.id) } ?? .chat(chat) : .chat(chat) } ?? .inbox
            its.newest = .init(title: x.title, words: x.question?.words ?? (x.status.line.isEmpty ? x.status.title : x.status.line), open: way.text, since: date(x.at)?.timeIntervalSince1970)
        }
        return its
    }
}

/// The phone's part in it: Apple's Live Activities, and the widget
protocol LiveParts: AnyObject {
    /// Shared with the extension. Nothing where the app has no group
    var folder: LiveFolder? { get }
    /// Whether the person lets this app show any
    var may: Bool { get }
    /// `news`: one has come, has got its address or is over, or `may` or `address` is another
    func begin(_ news: @escaping () async -> Void)
    /// Those that go on here, each with its address once Apple has given one
    var runs: [(run: String, address: String?)] { get }
    /// Takes these from the screen at once; without a list all of them
    func end(_ runs: [String]?) async
    /// Where one is begun from afar, as far as that is known
    var address: String? { get }
    /// Asks Apple for it. Without a way to Apple it never comes back
    func start() async -> String
    /// Whether the widget stands anywhere, and where it is told
    func widget() async throws -> (stands: Bool, address: String?)
    /// Whether the person lets this app's notifications be read on the locked phone
    func isOpen() async -> Bool
    /// The widget is drawn anew
    func reload()
}
