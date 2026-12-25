import Foundation

/// Where the workspaces are.
nonisolated enum Service {
    /// As `HUB` in crates/ensemble-cloud/src/settings.rs: where a number is typed for, and a code that comes without an address.
    static let standard = URL(string: "https://ensemble-workspace.infinityopus.workers.dev")!
    /// Our privacy policy on the website (privacy-policy.md). Apple wants it within reach in the app.
    static let policy = URL(string: "https://ensemble.infinityopus.workers.dev/privacy")!

    /// The address in a link counts when it is https, or on this device itself, as for a page in a browser. It is written as a browser writes an origin, since
    /// this phone signs it wherever it signs in (`Link.open`).
    static func of(_ link: String) -> URL {
        guard let at = URLComponents(string: String(link.prefix { $0 != "#" })), let host = at.host, !host.isEmpty else { return standard }
        guard at.scheme == "https" || (at.scheme == "http" && host == "127.0.0.1") else { return standard }
        var its = URLComponents()
        (its.scheme, its.host, its.port) = (at.scheme, host.lowercased(), at.port == (at.scheme == "https" ? 443 : 80) ? nil : at.port)
        return its.url ?? standard
    }
}

/// One connection to the service.
final class Socket {
    private static let session: URLSession = {
        let its = URLSessionConfiguration.ephemeral
        // It is quiet for as long as nothing happens
        its.timeoutIntervalForRequest = 7 * 24 * 3600
        its.httpShouldSetCookies = false
        return URLSession(configuration: its)
    }()

    private let task: URLSessionWebSocketTask
    private var said = 0, out = 0 // messages, and how many of them are out
    private var asked = 0 // which of them was the last ping
    private var came = 0
    private var moved = ContinuousClock.now // when something came last, or was said after it, or got out that stood before a ping, or the ping itself
    /// Something was said, and nothing has come since
    private(set) var isOwed = false
    private var closing = false

    init(_ service: URL, _ path: String) {
        var its = URLComponents(url: service.appending(path: "v1/\(path)"), resolvingAgainstBaseURL: false)!
        its.scheme = service.scheme == "https" ? "wss" : "ws"
        task = Self.session.webSocketTask(with: its.url!)
        task.maximumMessageSize = 32 * 1024 * 1024
        task.resume()
    }

    /// In the order of the calls.
    func send(_ text: String) {
        guard !closing else { return }
        said += 1
        // Only the first one counts, or whoever goes on asking over a dead connection would never learn that it is one
        if !isOwed { (isOwed, moved) = (true, .now) }
        task.send(.string(text)) { _ in
            Task { @MainActor in self.sent() }
        }
    }

    private func sent() {
        out += 1
        if out <= asked { moved = .now }
        if closing, out == said { cut() }
    }

    /// The next message; throws when the connection is over.
    func next() async throws -> String {
        let message = try await task.receive()
        came += 1
        (isOwed, moved) = (false, .now)
        return switch message {
        case .string(let text): text
        case .data(let data): String(decoding: data, as: UTF8.self)
        @unknown default: ""
        }
    }

    /// Comes back when nothing has come for so long. `most` is asked again after each wait, since it may be another by then.
    func quiet(_ most: () -> Duration) async throws {
        while case let until = moved + most(), until > .now { try await Task.sleep(until: until) }
    }

    /// Whether the other end is still there: it answers a ping, for which the workspace doesn't wake, and all else that comes is as good. A line that is only
    /// slow has time: `most` counts from when the ping got out, behind whatever goes out before it.
    func answers(within most: Duration) async throws -> Bool {
        let before = came
        send("ping")
        (asked, moved) = (said, .now)
        while came == before {
            if moved + most <= .now { return false }
            try await Task.sleep(until: moved + most)
        }
        return true
    }

    /// With what the service closed it.
    var code: Int { task.closeCode.rawValue }

    /// What was said before still goes out, if it does so at once.
    func close() {
        guard !closing else { return }
        closing = true
        if out == said { return cut() }
        Task {
            try? await Task.sleep(for: .seconds(2))
            cut()
        }
    }

    func cut() {
        closing = true
        task.cancel(with: .normalClosure, reason: nil)
    }
}
