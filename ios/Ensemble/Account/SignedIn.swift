import CoreGraphics
import CryptoKit
import Foundation
import Observation

/// Who is signed in on this phone, and what the person can do about it: sign in, look at the account, sign out, delete it. The one place that keeps the
/// session. Signing in lets no device in: that takes the number of a computer (sign-in.md, rule 3), which is `Phone`'s.
///
/// One `SignedIn` is in the environment. Nothing is known before the first `wake()`, and nothing is asked by a clock.
@Observable
final class SignedIn {
    /// The logins that the service offers. Nothing: it hasn't said yet. None: signing in isn't open, and nothing of it shows
    private(set) var logins: [Login]?
    /// Why the service couldn't be asked for them
    private(set) var cantAsk: AccountService.Fault?

    private(set) var person: Person?
    private(set) var face: CGImage?
    /// What the account's page shows, as the service said it last, and when
    private(set) var has: Has?
    private(set) var heard: Date?
    /// Why it couldn't say it the last time
    private(set) var isAway: AccountService.Fault?
    /// The person's computers, by the sign-in itself or by what came later
    private(set) var computers: [Has.Device] = []

    /// The login that is under way
    private(set) var trying: Login?
    private(set) var failed: Failed?
    struct Failed: Equatable { let login: Login, words: String }

    nonisolated enum Leaving { case signsOut, deletes }
    private(set) var leaving: Leaving?
    /// Why that didn't work
    private(set) var stays: String?
    /// Deleting waits for a login of just now, and this is its way to Apple then: with one of the same person it goes on by itself
    private var goesOn: (() async throws -> String)?
    var wantsLogin: Bool { goesOn != nil }

    /// What has happened to the account since the person last looked, to be said once. It waits for them also when the app is closed meanwhile
    private(set) var news: News?
    nonisolated enum News: String { case ended, withdrawn, signedOut, deleted, deletedWithApple }

    // ---------- behind it ----------

    @ObservationIgnored let service: AccountService
    @ObservationIgnored private let safe: any Safe
    @ObservationIgnored private let place: URL
    @ObservationIgnored private let withdrawn: (String) async -> Bool
    @ObservationIgnored private var folder: AccountFolder?
    @ObservationIgnored private var session: String?
    /// Whose Apple account it is, for Apple's word that the person has withdrawn it
    @ObservationIgnored private var apple: String?
    @ObservationIgnored private var asksLogins = false
    @ObservationIgnored private var asked = Date.distantPast
    @ObservationIgnored private var asksAccount = false
    /// This phone, which says on its own connection with which session it is signed in. So the session ends when the person takes the phone off their devices
    @ObservationIgnored weak var phone: Phone? {
        didSet { phone?.enters = { [weak self] in Task { await self?.saysWhichPhone() } } }
    }

    init(service: AccountService = AccountService(), safe: any Safe = SessionInKeychain(), folder: URL,
         withdrawn: @escaping (String) async -> Bool = AppleAccount.isWithdrawn) {
        (self.service, self.safe, place, self.withdrawn) = (service, safe, folder, withdrawn)
    }

    // ---------- opening ----------

    /// The app is in front. The first time it reads what is kept, before it returns; so call it before the first page is drawn.
    func wake() {
        if folder == nil { read() }
        guard session != nil else { return }
        Task { await looksAtApple() }
        // Each answer puts the session's end 30 days from then, so somebody who uses the app stays signed in
        if heard.map({ $0.timeIntervalSinceNow < -3600 }) ?? true { Task { await look() } }
    }

    private func read() {
        let folder = AccountFolder(place)
        self.folder = folder
        news = folder[.news]?.string.flatMap(News.init)
        logins = folder[.logins]?.list?.compactMap { $0.string.flatMap(Login.init) }
        let kept = folder[.account], session = safe.get()
        guard let person = Person(kept?["person"]), let session else {
            // One without the other: the app was deleted and is new here, or came with a backup to another phone. Then nobody is signed in.
            if let session { Task { [service] in try? await service.signOut(session) } }
            safe.put(nil)
            folder[.account] = nil
            return
        }
        (self.session, self.person, apple) = (session, person, kept?["apple"]?.string)
        has = Has(kept?["has"])
        heard = kept?["heard"]?.number.map { Date(timeIntervalSince1970: $0) }
        computers = has?.computers ?? Self.computers(kept?["computers"])
        draw()
        Task { [weak self] in
            for await _ in AppleAccount.withdrawals { await self?.looksAtApple() }
        }
        // It may be connected already, when iOS has started the app behind the others
        Task { await saysWhichPhone() }
    }

    private static func computers(_ v: JSON?) -> [Has.Device] { (v?.list ?? []).enumerated().compactMap { Has.Device(computer: $1, id: "\($0)") } }

    private func draw() {
        guard let picture = person?.picture else { return face = nil }
        Task {
            let made = await AccountPicture.decode(picture)
            if person?.picture == picture { face = made }
        }
    }

    // ---------- signing in ----------

    /// Which logins there are, for a page that shows them. At most once a minute, or `again`, when the person asks.
    func looksForLogins(again: Bool = false) async {
        guard person == nil || wantsLogin, !asksLogins, again || cantAsk != nil || asked.timeIntervalSinceNow < -60 else { return }
        asksLogins = true
        defer { asksLogins = false }
        do {
            let now = try await service.logins()
            asked = .now
            if cantAsk != nil { cantAsk = nil }
            if logins != now {
                logins = now
                folder?[.logins] = .list(now.map { .string($0.rawValue) })
            }
        } catch { cantAsk = error as? AccountService.Fault ?? .away }
    }

    /// Google or GitHub, on the service's page in the browser that `opens` shows; it comes back with the address that the page ended at. It throws
    /// `CancellationError` when the person has closed it.
    func signIn(with login: Login, _ opens: (URL) async throws -> URL) async {
        await tries(login) {
            // New ones for every try: the answer counts only with this `state`, and its code only with this verifier, which leaves the phone now at the earliest
            let state = Data.random(32).b64, verifier = Data.random(32).b64
            let back = try await opens(service.page(login, state: state, challenge: Data(SHA256.hash(data: Data(verifier.utf8))).b64))
            let said = URLComponents(url: back, resolvingAgainstBaseURL: false)
            func value(_ name: String) -> String? { said?.queryItems?.first { $0.name == name }?.value }
            var at = said
            at?.query = nil
            guard at?.string == service.back.absoluteString, value("state") == state else { throw AccountService.Fault.said(A.notSure) }
            // Cancelled at Google or GitHub: the same as here
            if value("error") == "access_denied" { throw CancellationError() }
            guard let code = value("code") else { throw AccountService.Fault.said(A.notSure) }
            return ["code": .string(code), "verifier": .string(verifier)]
        }
    }

    /// Sign in with Apple. `asks` gets the nonce as Apple shall have it, and gives what Apple says.
    func signInWithApple(_ asks: (_ nonce: String) async throws -> AppleAccount) async {
        await tries(.apple) {
            let nonce = Data.random(32).b64
            let said = try await asks(SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined())
            // Apple tells the name once ever. It stays here until the service has it, so that a try that fails doesn't lose it.
            if let name = said.name { folder?[.name] = ["user": .string(said.user), "name": .string(name)] }
            let kept = folder?[.name].flatMap { $0["user"]?.string == said.user ? $0["name"] : nil }
            apple = said.user
            return ["apple": .string(said.token), "nonce": .string(nonce), "name": kept]
        }
    }

    private func tries(_ login: Login, _ proves: () async throws -> JSON) async {
        let deletes = wantsLogin, before = apple
        guard trying == nil, person == nil || deletes else { return }
        (trying, failed) = (login, nil)
        defer { trying = nil }
        do {
            let came = try await service.signIn(try await proves())
            if deletes { try await deletesNow(came, with: login) } else { enter(came, with: login) }
        } catch {
            apple = before
            if !(error is CancellationError) { failed = Failed(login: login, words: A.notSignedIn(error as? AccountService.Fault ?? .away, deletes: deletes)) }
        }
    }

    private func enter(_ came: AccountService.Entered, with login: Login) {
        safe.put(came.session)
        (session, person, computers) = (came.session, Person(came.person), Self.computers(came.computers))
        (has, heard, isAway, stays) = (nil, nil, nil, nil)
        hasSaid()
        if login == .apple { folder?[.name] = nil } else { apple = nil }
        folder?[.account] = ["person": came.person, "computers": came.computers, "apple": apple.map(JSON.string)]
        draw()
        Task { await look() }
        Task { await saysWhichPhone() }
    }

    /// The person has seen that it failed, or tries another way.
    func forgetsFailure() { if failed != nil { failed = nil } }

    // ---------- the account ----------

    /// What the account's page shows, anew.
    func look() async {
        guard let session, !asksAccount else { return }
        asksAccount = true
        defer { asksAccount = false }
        do {
            let all = try await service.account(session)
            // Signed out meanwhile
            if session == self.session { takes(all) }
        } catch AccountService.Fault.over {
            if session == self.session { ends(.ended) }
        } catch { if session == self.session { isAway = error as? AccountService.Fault ?? .away } }
    }

    private func takes(_ all: JSON) {
        guard let its = Has(all) else { return }
        if its.person != person {
            let other = its.person.picture != person?.picture
            person = its.person
            if other { draw() }
        }
        if has != its { has = its }
        if computers != its.computers { computers = its.computers }
        if isAway != nil { isAway = nil }
        heard = .now
        folder?[.account] = ["person": all["person"], "has": all, "heard": .number(Date.now.timeIntervalSince1970), "apple": apple.map(JSON.string)]
    }

    /// At every connection, and right after signing in. A phone that hasn't said it is signed out with the next one that is taken off (sign-in.md, section 8)
    private func saysWhichPhone() async {
        guard let session, let phone else { return }
        // Removed, it has no connection any more to say it on, and the service knows
        if phone.account.barred == .removed { return await look() }
        do { try await phone.askWorkspace("account.is", ["session": .string(session)]) } catch {
            // Whatever else it is, it is said again at the next connection
            if (error as? Refused)?.code == "over", session == self.session { ends(.ended) }
        }
    }

    private func looksAtApple() async {
        guard let session, let apple, await withdrawn(apple), session == self.session else { return }
        ends(.withdrawn)
        try? await service.signOut(session)
    }

    // ---------- leaving ----------

    /// Whether it worked. The session has to end on the service, so without an answer the person stays signed in.
    @discardableResult func signOut() async -> Bool {
        await leaves(.signsOut) {
            try await service.signOut($0)
            return .signedOut
        }
    }

    /// The account and everything the service has of it, for good. Somebody who uses Sign in with Apple is asked by Apple once more (`asksApple`): with the
    /// new code of that the service takes its authorization at Apple back. It throws `CancellationError` when they have closed it, and nothing is deleted.
    @discardableResult func delete(_ asksApple: @escaping () async throws -> String) async -> Bool {
        let usesApple = person?.with.contains(Login.apple.name) == true
        return await leaves(.deletes) { session in
            var code: String?
            if usesApple {
                // Without Apple's answer the account goes all the same, and the person hears what is left at Apple
                do { code = try await asksApple() } catch let e as CancellationError { throw e } catch {}
            }
            let asked = Date.now
            do { try await service.delete(session, apple: code) } catch let e as AccountService.Fault {
                // Apple's code wasn't used and counts for five minutes: until then Apple needn't ask again
                if case .login = e { goesOn = { if let code, asked.timeIntervalSinceNow > -4 * 60 { code } else { try await asksApple() } } }
                throw e
            }
            return usesApple && code == nil ? .deletedWithApple : .deleted
        }
    }

    /// Somebody has signed in so that the account can be deleted. Only when it is theirs, and they are still at it
    private func deletesNow(_ came: AccountService.Entered, with login: Login) async throws {
        do {
            guard let before = session, let person else { throw CancellationError() }
            // Nothing names a person but the moment they began, which no login changes
            let was = try await service.account(before)["person"]?["since"]?.number, all = try await service.account(came.session)
            // Gone back meanwhile, or signed out
            guard before == session, let asksApple = goesOn else { throw CancellationError() }
            guard let was, was == all["person"]?["since"]?.number else { throw AccountService.Fault.said(A.another(than: person)) }
            safe.put(came.session)
            session = came.session
            if login == .apple { folder?[.name] = nil } else { apple = nil }
            takes(all)
            Task { [service] in try? await service.signOut(before) }
            Task { await saysWhichPhone() }
            await delete(asksApple)
        } catch {
            Task { [service] in try? await service.signOut(came.session) }
            // The one of before may be over by now
            Task { await look() }
            throw error
        }
    }

    private func leaves(_ how: Leaving, _ asks: (String) async throws -> News) async -> Bool {
        guard let session, leaving == nil else { return false }
        (leaving, stays, goesOn) = (how, nil, nil)
        defer { leaving = nil }
        do {
            ends(try await asks(session))
            return true
        } catch is CancellationError {
            return false
        } catch AccountService.Fault.over {
            // Signing out has nothing left to do. Whether an account is deleted, this doesn't say.
            ends(how == .signsOut ? .signedOut : .ended)
            return how == .signsOut
        } catch {
            stays = how == .signsOut ? A.notSignedOut(error as? AccountService.Fault ?? .away) : A.notDeleted(error as? AccountService.Fault ?? .away)
            return false
        }
    }

    private func ends(_ news: News) {
        safe.put(nil)
        folder?[.account] = nil
        (session, apple, person, face, has, heard, isAway, computers, stays, goesOn) = (nil, nil, nil, nil, nil, nil, nil, [], nil, nil)
        self.news = news
        folder?[.news] = .string(news.rawValue)
    }

    /// The person has read it.
    func hasSaid() {
        guard news != nil else { return }
        news = nil
        folder?[.news] = nil
    }
    func forgetsStays() {
        if stays != nil { stays = nil }
        if wantsLogin { goesOn = nil }
        forgetsFailure()
    }
}
