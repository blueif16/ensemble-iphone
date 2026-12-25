import CryptoKit
import Foundation

// Joining a workspace, with a code from the computer that is scanned there or that comes for the number that is typed here, and what is known of the ones
// this phone has joined (the first half of phone/link/hub.js).

extension Link {
    /// Where the keys lie. A trial puts its own here.
    static var shelf: any Shelf = Keychain()

    static let answersIn = Duration.seconds(10) // a computer has this long to answer

    // --- what this device keeps ---

    /// The workspaces this device has joined, as the list had them last.
    static func joined() async -> [Joined] { shelf.all().map(shown) }

    /// Forgets a workspace and this device's key for it.
    static func forget(_ id: String) async { shelf.remove(id) }

    private static func shown(_ known: Known) -> Joined {
        guard let list = Roster(known.list, workspace: known.id, account: known.account), let me = try? idOf(known.signs.publicKey.rawRepresentation) else {
            return Joined(id: known.id, used: known.used, computers: [], again: true)
        }
        return Joined(id: known.id, used: known.used, rights: list.computers.first { $0.id == me }?.rights, computers: list.others.map { Device(id: $0.id, name: $0.name) }, again: false)
    }

    // --- codes ---

    private struct Code {
        let service: URL
        let workspace, secret, computer: String
        let account, proof: Data

        /// A code from a computer: `2.<workspace>.<secret>.<computer's name>.k-<the account's key, and a secret the workspace never sees>`, alone or behind
        /// the `#` of a link.
        init?(_ text: String) {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let code = text.split(separator: "#", omittingEmptySubsequences: false).last ?? ""
            guard let at = code.range(of: ".k-", options: .backwards), let own = Data(b64: String(code[at.upperBound...])), own.count == 64 else { return nil }
            let parts = code[..<at.lowerBound].split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            guard parts.count > 2, parts[0] == "2", parts[1].wholeMatch(of: /[0-9a-f]{32}/) != nil, Data(b64: parts[2])?.count == 32 else { return nil }
            (service, workspace, secret) = (Service.of(text), parts[1], parts[2])
            let name = parts.count > 3 ? parts[3].removingPercentEncoding ?? "" : ""
            computer = name.isEmpty ? "The computer" : name
            (account, proof) = (Data(own.prefix(32)), Data(own.suffix(32)))
        }
    }

    /// The name of the computer the code is from. Nothing when it isn't a code.
    static func readCode(_ text: String) -> String? { Code(text)?.computer }

    /// The squares of a link, for another phone's camera.
    static func squares(_ words: String) -> (side: Int, dark: [Bool]) {
        let dark = NoiseLine.squares(words) ?? Data()
        return (Int(Double(dark.count).squareRoot()), dark.map { $0 == 1 })
    }

    // --- one connection ---

    /// What the computer that shows this number hands over: the link to join it with (`pair`). Only its first two digits are said to anybody. Each call is
    /// one of the few tries the number has, so nothing here tries again by itself. Throws `wrong` (`left`: how many tries are left), `gone` (no computer
    /// shows this number), `none` (that computer isn't connected to the service yet), `busy` or `unreachable`.
    static func linkFor(number: String) async throws -> String { try await linkFor(number: number, at: Service.standard) }

    static func linkFor(number: String, at service: URL) async throws -> String {
        guard let its = Exchange(number) else { throw LinkError(code: "unreachable") }
        let socket = Socket(service, "pair/\(number.prefix(2))")
        var waits = Deadline(socket)
        defer {
            waits.end()
            socket.close()
        }
        func say(_ m: JSON) {
            waits.end()
            waits = Deadline(socket)
            socket.send(m.text)
        }
        say(["t": "hi", "a": .string(its.first.b64)])
        do {
            while true {
                guard let m = JSON(try await socket.next()) else { throw LinkError(code: "unreachable") }
                switch m["t"]?.string {
                case "no":
                    let code = m["code"]?.string ?? ""
                    throw LinkError(code: ["wrong", "gone", "none", "busy"].contains(code) ? code : "unreachable", left: m["left"]?.int)
                case "hi":
                    guard its.answered(Data(b64: m["b"]?.string)) else { throw LinkError(code: "unreachable") }
                    say(["t": "proof", "sealed": .string(try its.seal(#"{"has":false}"#).b64)])
                case "link":
                    // What doesn't open wasn't sealed by that computer
                    return try its.open(Data(b64: m["sealed"]?.string) ?? Data())
                default: continue
                }
            }
        } catch let error as LinkError {
            throw error
        } catch {
            throw LinkError(code: "unreachable", words: "\(error)")
        }
    }

    /// Opens a connection and signs `first` (`join` or `sign_in`) with the key, for this service alone (cloud/src/keys.ts, `signInHash`).
    static func open(_ service: URL, _ workspace: String, _ key: Curve25519.Signing.PrivateKey, _ first: JSON) async throws -> Socket {
        let socket = Socket(service, "w/\(workspace)/socket")
        let waits = Deadline(socket, .seconds(15))
        defer { waits.end() }
        do {
            while true {
                guard let m = JSON(try await socket.next()), m["t"]?.string == "challenge", let nonce = Data(b64: m["nonce"]?.string) else { continue }
                let sig = try key.signature(for: sha256(Data("ensemble-hub/2 sign-in".utf8), Data(workspace.utf8), nonce, Data(service.absoluteString.utf8)))
                var says = first
                says["key"] = .string(key.publicKey.rawRepresentation.b64)
                says["sig"] = .string(sig.b64)
                socket.send(says.text)
                return socket
            }
        } catch {
            socket.close()
            throw LinkError(code: "unreachable", words: waits.over ? "no answer" : "the connection broke")
        }
    }

    /// Joins the workspace the code is for. The computer lets in by itself whoever proves to it that it had the code. Throws `bad_code`, `used`, `expired`,
    /// `refused`, `away` (the computer isn't there now; the code stays good) or `unreachable`.
    static func pair(_ code: String, name: String) async throws -> Joined {
        guard let its = Code(code) else { throw LinkError(code: "bad_code") }
        // One that joins again stays the same device
        let before = shelf.get(its.workspace), key = (try? before?.signs) ?? Curve25519.Signing.PrivateKey()
        let sealing = Data.random(32)
        guard let seal = NoiseLine.publicKey(of: sealing) else { throw LinkError(code: "unreachable") }
        let me = idOf(key.publicKey.rawRepresentation), mine = card(secret: its.proof, workspace: its.workspace, key: key.publicKey.rawRepresentation, seal: seal)
        let seen = before.flatMap { Roster($0.list, workspace: its.workspace, account: its.account)?.number } ?? 0
        let socket = try await open(its.service, its.workspace, key, ["t": "join", "code": .string(its.secret), "name": .string(name), "card": mine])
        let waits = Deadline(socket)
        defer {
            waits.end()
            socket.close()
        }
        var wasOld = false
        while true {
            guard let text = try? await socket.next() else {
                if wasOld { throw LinkError(code: "unreachable", words: "no list with this phone") }
                throw waits.over ? LinkError(code: "away") : LinkError(code: "unreachable", words: "the connection broke")
            }
            guard let m = JSON(text) else { continue }
            if m["t"]?.string == "error" {
                let code = m["error"]?["code"]?.string ?? ""
                let said = ["used", "expired", "refused", "bad_code", "away"].contains(code) ? code : code == "not_allowed" ? "refused" : "unreachable"
                throw LinkError(code: said, words: m["error"]?["words"]?.string ?? "")
            }
            guard m["t"]?.string == "computers" else { continue }
            guard let list = m["roster"]?.string, let all = Roster(list, workspace: its.workspace, account: its.account) else {
                throw LinkError(code: "unreachable", words: "a list that nobody of the account signed")
            }
            // It is in with the first list that has it, by the key made just now. One from before may still name a computer that was removed since, whatever the
            // workspace says. The right one may be on its way, when another computer has changed the list in between
            guard all.number >= seen, all.computers.contains(where: { $0.id == me && $0.seal == seal.b64 }) else {
                wasOld = true
                continue
            }
            let known = Known(id: its.workspace, service: its.service, used: .now, key: key.rawRepresentation, account: its.account, sealing: sealing, list: list)
            shelf.put(known)
            return shown(known)
        }
    }
}

/// How long an answer is waited for: then the connection it was to come on is closed, and `over` says why.
private final class Deadline {
    private(set) var over = false
    private var timer: Task<Void, Never>?

    init(_ socket: Socket, _ most: Duration = Link.answersIn) {
        timer = Task { [weak self] in
            guard (try? await Task.sleep(for: most)) != nil else { return }
            self?.over = true
            socket.cut()
        }
    }
    func end() { timer?.cancel() }
}
