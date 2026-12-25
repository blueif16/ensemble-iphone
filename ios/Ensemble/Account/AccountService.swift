import Foundation

/// What the phone asks the service about the person. `session`: 43 letters, the phone's proof of who is signed in.
nonisolated struct AccountService: Sendable {
    var at = Service.standard

    /// Why something didn't work
    nonisolated enum Fault: Error, Equatable {
        /// This phone has no connection: nothing has reached the service
        case offline
        /// It didn't answer, or nothing that can be read
        case away
        /// The session is over
        case over
        /// It wants to be sure first that it's the person, by a login of just now, and says so
        case login(String)
        /// The service says why
        case said(String)
    }

    nonisolated struct Entered: Sendable { let session: String, person: JSON, computers: JSON? }

    // It keeps nothing of what it asks: no cookie, no copy of an answer
    private static let asks: URLSession = {
        let its = URLSessionConfiguration.ephemeral
        its.timeoutIntervalForRequest = 15
        its.httpCookieStorage = nil
        its.urlCache = nil
        return URLSession(configuration: its)
    }()

    /// The logins that are set up there. None while signing in isn't open
    func logins() async throws -> [Login] {
        let its = try await ask("GET", "v1/sign-in")
        guard its["open"]?.bool == true else { return [] }
        let with = (its["with"]?.list ?? []).compactMap(\.string)
        return Login.allCases.filter { with.contains($0.rawValue) }
    }

    /// The page to open in the browser
    func page(_ login: Login, state: String, challenge: String) -> URL {
        at.appending(path: "sign-in").appending(queryItems: [
            URLQueryItem(name: "app", value: "phone"), URLQueryItem(name: "with", value: login.rawValue), URLQueryItem(name: "state", value: state), URLQueryItem(name: "challenge", value: challenge),
        ])
    }

    /// Where that page ends. iOS gives this address to our app alone: the app names the service among its own (App/Ensemble.entitlements), and the service the
    /// app (cloud/src/apple.ts). One that begins with `ensemble:` any app could have opened, and signed in as the person
    var back: URL { at.appending(path: "signed-in") }

    /// `proof`: a code and its verifier, or what Apple said
    func signIn(_ proof: JSON) async throws -> Entered {
        let its = try await ask("POST", "v1/phone/sign-in", proof)
        guard let session = its["session"]?.string, session.wholeMatch(of: /[A-Za-z0-9_-]{43}/) != nil, let person = its["person"], Person(person) != nil else { throw Fault.away }
        return Entered(session: session, person: person, computers: its["computers"])
    }

    func account(_ session: String) async throws -> JSON {
        // With how much there is from each computer
        let its = try await ask("GET", "v1/account", session: session, query: [URLQueryItem(name: "sizes", value: "1")])
        guard Has(its) != nil else { throw Fault.away }
        return its
    }
    func signOut(_ session: String) async throws { _ = try await ask("POST", "v1/sign-out", session: session) }
    /// `apple`: a new authorization code from Sign in with Apple
    func delete(_ session: String, apple: String?) async throws { _ = try await ask("POST", "v1/account/delete", ["sure": true, "apple": apple.map(JSON.string)], session: session) }

    /// What to open on a computer to get Ensemble there: it leads to signing in, and from there to the download for that computer
    var download: URL { at.appending(path: "account") }

    private func ask(_ method: String, _ path: String, _ body: JSON? = nil, session: String? = nil, query: [URLQueryItem] = []) async throws -> JSON {
        var request = URLRequest(url: query.isEmpty ? at.appending(path: path) : at.appending(path: path).appending(queryItems: query))
        request.httpMethod = method
        if let session { request.setValue("Bearer \(session)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = body.data
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data, answer: URLResponse
        do { (data, answer) = try await Self.asks.data(for: request) } catch let e as URLError {
            throw [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff].contains(e.code) ? Fault.offline : .away
        }
        let status = (answer as? HTTPURLResponse)?.statusCode ?? 0
        if status == 204 { return .null }
        let its = JSON(data: data)
        if status == 200, let its { return its }
        if status == 401, session != nil { throw Fault.over }
        guard let words = its?["error"]?["words"]?.string, !words.isEmpty else { throw Fault.away }
        throw its?["error"]?["code"] == "login" ? Fault.login(words) : .said(words)
    }
}
