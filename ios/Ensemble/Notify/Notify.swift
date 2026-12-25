import Foundation
import Observation

/// Whether this phone rings when something waits for the person (phone/notify.js): the phone's own leave for it, the address its messages go to, which only
/// the workspace gets, and what they are sealed with, which only the computers get. What rings, and when, each computer settles for its own
/// (cloud-copies.md, section 7; iphone-app.md, "Notifications").
///
/// What the app has to do for it, beside the switch:
/// - The app delegate, when the app has launched: `AppleNotices.shared.begin(register: application.registerForRemoteNotifications, unregister:
///   application.unregisterForRemoteNotifications)`. Without it `state` is `none`.
/// - The app delegate, when Apple has answered: `AppleNotices.shared.registered(token)`, and `registered(nil)` when it failed.
/// - The frame, once: `phone.notify.goes = { ways.open($0) }`. A tap that opened the app before that isn't lost.
@Observable
final class Notify {
    /// `none`: there are none here · `refused`: in the phone's settings
    nonisolated enum State: Sendable { case none, refused, off, on }

    /// The phone's part in it. A trial puts its own here.
    @ObservationIgnored static var notices: (any Notices)?

    @ObservationIgnored weak var phone: Phone? {
        didSet {
            phone?.meets = { [weak self] c in
                Task {
                    await self?.inTurn {
                        try await self?.says(c)
                        return nil
                    }
                }
            }
            phone?.holds = { [weak self] rings in Task { await self?.holds(rings) } }
        }
    }

    /// What the last thing asked here came to, when the switch doesn't say it
    private(set) var said: String?
    private var leave: Leave? // nothing before the phone was asked
    private var turns = 0 // `state` is read anew
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private var looked = false
    // What rings here still, as the workspace said last on this connection. It does so at the beginning of each
    @ObservationIgnored private var held: [String]?

    /// Where a notification leads that the person has tapped
    @ObservationIgnored var goes: ((Way) -> Void)? {
        didSet { Self.notices?.tapped = goes.map { goes in { to in goes(Way(to) ?? .inbox) } } }
    }

    private var wanted: Bool { phone?.account.known.map { phone?.keep[typed: "notify"]?.string == $0.id } ?? false }

    var state: State {
        _ = turns
        if Self.notices == nil || phone == nil { return .none }
        if leave == .refused { return .refused }
        return wanted && leave ?? .given == .given ? .on : .off
    }

    func turnOn() async {
        guard let notices = Self.notices, let id = phone?.account.known?.id else { return }
        leave = await notices.ask()
        // While that question stood there, the phone can have been removed: then there is nobody any more to make keys for
        guard leave == .given, phone?.account.barred == nil, phone?.account.known?.id == id else { return turns += 1 }
        phone?.keep[typed: "notify"] = .string(id)
        await inTurn { [self] in
            do { try await subscribe() } catch {
                phone?.keep[typed: "notify"] = nil
                throw error
            }
            return nil
        }
    }

    /// At once here, whatever is under way. The workspace and the computers have a few seconds to hear of it, since "Disconnect this phone" waits for this:
    /// without its keys the phone shows nothing of what comes, also when they don't.
    func turnOff() async {
        phone?.keep[typed: "notify"] = nil
        last?.cancel()
        unsubscribe()
        await inTurn { [self] in
            do {
                try await within(.seconds(3)) { [self] in
                    async let off = phone?.askWorkspace("push.off")
                    async let told: () = tells()
                    _ = try? await off
                    try await told
                }
            } catch let e as Refused where e.code == "lost" {}
            return nil
        }
    }

    func test() async {
        await inTurn { [self] in
            do { try await sendTest() } catch let e as Refused where e.code == "gone" {
                try await subscribe()
                try await sendTest()
            }
            return W.notifySent
        }
    }
    // The workspace itself gives Apple 20 seconds, so this may take longer than another question to a computer
    private func sendTest() async throws {
        guard let phone else { return }
        try await within(.seconds(25)) { try await phone.ask("push.test", nil, of: phone.any, id: UUID().uuidString.lowercased()) }
    }

    // One after the other, so that the look at an opening and a tap on the switch don't cross. Whoever cancels the last one cancels all that wait before it
    private func inTurn(_ act: @escaping () async throws -> String?) async {
        turns += 1
        let before = last
        let now = Task {
            await withTaskCancellationHandler { _ = await before?.value } onCancel: { before?.cancel() }
            do {
                try Task.checkCancellation()
                said = try await act()
            } catch is CancellationError {} catch let e as Refused {
                said = ["away", "lost"].contains(e.code) ? W.notifyNeeds : e.words.isEmpty ? W.notifyFailed : e.words
            } catch { said = W.notifyFailed }
            turns += 1
        }
        last = now
        await now.value
    }

    // What `act` gives, if it does so in time. No question that is asked here ends by itself when nobody answers: not Apple's, and not the others' while the
    // connection only seems to be there. An answer that comes later is nobody's any more. `why`: the code of the refusal then
    @discardableResult
    func within<Its: Sendable>(_ most: Duration = Link.answersIn, or why: String = "lost", _ act: @escaping () async throws -> Its) async throws -> Its {
        try Task.checkCancellation()
        let (answers, say) = AsyncThrowingStream<Its, any Error>.makeStream()
        Task { do { say.yield(try await act()) } catch { say.finish(throwing: error) } }
        let limit = Task {
            try await Task.sleep(for: most)
            say.finish(throwing: Refused(code: why))
        }
        defer { limit.cancel() }
        for try await its in answers { return its }
        throw CancellationError()
    }

    // Tells the workspace where this phone is reached, and the computers how to seal for it
    private func subscribe() async throws {
        try await reached()
        try await tells()
    }

    private func reached() async throws {
        guard let notices = Self.notices, let phone else { return }
        try Task.checkCancellation() // `forget` came first, and what it took away stays away
        if notices.keys == nil { notices.keys = RingKeys() }
        // The Keychain didn't take them, and without them nothing that comes can be read
        guard notices.keys != nil else { throw Refused(code: "failed") }
        let address = try await within(or: Self.silent) { try await notices.address() }
        do { try await within { try await phone.askWorkspace("push.on", ["endpoint": .string(address)]) } } catch let e as Refused where e.code == "gone" {
            // Its messages come back although the phone still has it: another one, once
            notices.end()
            let other = try await within(or: Self.silent) { try await notices.address() }
            try await within { try await phone.askWorkspace("push.on", ["endpoint": .string(other)]) }
        }
    }
    private static let silent = "silent" // Apple says nothing: a network that doesn't let this phone reach it

    /// This phone isn't connected to those that rang it any more, or the app is new on it: nothing of theirs is shown, what still comes can't be read, and Apple
    /// has no address for it. All of that is done here, so nobody has to be reached for it.
    func forget() {
        if phone == nil { return }
        last?.cancel()
        unsubscribe()
        guard let notices = Self.notices else { return }
        notices.clear()
        notices.waits.put([:], of: [])
        notices.badge(0)
    }

    private func unsubscribe() {
        Self.notices?.keys = nil
        Self.notices?.end()
    }

    /// Tells all of them at once. One that fails keeps no other from hearing it.
    private func tells() async throws {
        let all = (phone?.computers ?? []).map { c in Task { try await says(c) } }
        await withTaskCancellationHandler { for one in all { _ = await one.result } } onCancel: { all.forEach { $0.cancel() } }
        for one in all { try await one.value }
    }

    // Tells one computer how to seal for this phone, or that it doesn't ring. One that doesn't hear it now hears it when it is there again. `answers`: what can be
    // said to a notification on this phone may stand in it
    private func says(_ c: Computer) async throws {
        guard let phone else { return }
        do {
            if state == .on, let keys = Self.notices?.keys, let page = phone.account.room?.service {
                try await within { try await phone.ask("push.on", ["p256dh": .string(keys.publicKey.b64), "auth": .string(keys.auth.b64), "page": .string("\(page.absoluteString)/"), "answers": true], of: c) }
            } else {
                try await within { try await phone.ask("push.off", nil, of: c) }
            }
        } catch let e as Refused where e.code == "away" || e.code == "lost" {}
    }

    // What was answered or seen elsewhere no longer stands among the phone's notifications either. The workspace says what still holds.
    private func holds(_ rings: [String]) async {
        held = rings
        phone?.computers.forEach { phone?.outbox.flush($0) } // one of theirs may have waited for this
        guard let notices = Self.notices else { return }
        notices.take(await notices.shown().filter { !$0.rings.isEmpty && Set($0.rings).isDisjoint(with: rings) }.map(\.id))
    }

    /// Whether this rings here still. Nothing while the workspace hasn't said it
    func rings(_ ring: String) -> Bool? { state == .on ? held?.contains(ring) : false }

    /// The workspace is reached, or not any more. At each opening: Apple may have given the phone another address, or the person may have taken its leave back
    /// in the settings.
    func looks() {
        let reached = phone?.account.room != nil
        defer { looked = reached }
        if !reached { held = nil }
        guard reached, !looked, let notices = Self.notices else { return }
        Task {
            await inTurn { [self] in
                leave = await notices.leave()
                if state == .on {
                    // Without a word from Apple the address that the workspace has goes on
                    do { try await self.reached() } catch let e as Refused where e.code == Self.silent {}
                } else {
                    if wanted { _ = try? await within { [self] in try await phone?.askWorkspace("push.off") } }
                    if notices.keys != nil { unsubscribe() }
                }
                return nil
            }
        }
    }

    /// How much waits, for the app's icon. What a computer hasn't shown here yet stays as the last notification from it said.
    func counts() {
        guard let phone, let notices = Self.notices else { return }
        let waiting = phone.inbox.map(\.id) + phone.asks.list.map(\.id)
        let known = phone.computers.map(\.id).filter { phone.topic(.inbox, $0).state != nil }
        notices.waits.put(Dictionary(known.map { id in (id, waiting.count { Far.placeOf($0) == id }) }) { a, _ in a }, of: phone.computers.map(\.id))
        notices.badge(notices.waits.all)
    }
}
