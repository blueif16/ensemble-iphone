import CryptoKit
import Foundation
import Noise

// What this phone and the person's computers need to know and to trust each other through the workspace, which can read nothing of it and is taken at
// its word for nothing (across-devices.md, sections 3 and 5; cloud-copies.md, section 3): phone/link/across.js, the phone's half of
// crates/ensemble-link/src/across.rs.

nonisolated func sha256(_ parts: Data...) -> Data {
    var hash = SHA256()
    parts.forEach { hash.update(data: $0) }
    return Data(hash.finalize())
}

/// A device's id: 32 hex letters made from its public key.
nonisolated func idOf(_ key: Data) -> String {
    sha256(Data("ensemble-link/1 id".utf8), key).prefix(16).map { String(format: "%02x", $0) }.joined()
}

/// What a device signs instead of the bytes themselves, so that its signature is good for nothing else.
nonisolated private func toSign(_ bytes: Data) -> Data { Data("ensemble-link/1 device".utf8) + bytes }

// ---------- a number ----------

/// The exchange with the computer that shows a number (SPAKE2; across-devices.md, section 3), from the device where its eight digits are
/// typed. Both have one key afterwards if both had the same last six. Whoever carries the messages learns nothing of them, and can try one guess in
/// each exchange.
final class Exchange {
    /// For the computer.
    let first: Data
    private let line = NoiseLine()
    private var key: SymmetricKey?

    /// Nothing for what can't be a number.
    init?(_ number: String) {
        guard let first = line.call({ line, _ in noise_number(line) }, Data(number.utf8)) else { return nil }
        self.first = first
    }

    /// With the computer's message. False: it isn't one.
    func answered(_ theirs: Data?) -> Bool {
        key = theirs.flatMap { $0.isEmpty ? nil : line.call(noise_agree, $0) }.map { SymmetricKey(data: $0) }
        return key != nil
    }

    // Each direction has its own key, with which only one message is sealed: hence no number of its own for it
    private func sealing(to: String) throws -> SymmetricKey {
        guard let key else { throw LinkError(code: "unreachable") }
        return HKDF<SHA256>.deriveKey(inputKeyMaterial: key, salt: Data(), info: Data("ensemble pair 1 to \(to)".utf8), outputByteCount: 32)
    }
    private static let once = Data(count: 12)

    /// The one message for the computer, sealed.
    func seal(_ words: String) throws -> Data {
        let box = try AES.GCM.seal(Data(words.utf8), using: sealing(to: "owner"), nonce: .init(data: Self.once))
        return box.ciphertext + box.tag
    }

    /// The computer's one message. Throws when somebody else sealed it.
    func open(_ sealed: Data) throws -> String {
        let plain = try AES.GCM.open(.init(combined: Self.once + sealed), using: sealing(to: "new"))
        guard let words = String(data: plain, encoding: .utf8) else { throw LinkError(code: "unreachable") }
        return words
    }
}

// ---------- joining ----------

/// What a phone that joins hands the computer whose link it has, through the workspace: its sealing key, and the proof that both its keys come from
/// somebody who has that link (`secret`), and that it is a phone.
nonisolated func card(secret: Data, workspace: String, key: Data, seal: Data) -> JSON {
    let proof = HMAC<SHA256>.authenticationCode(for: Data("ensemble-link/1 phone join".utf8) + key + seal + Data(workspace.utf8), using: SymmetricKey(data: secret))
    return ["seal": .string(seal.b64), "proof": .string(Data(proof).b64), "phone": true]
}

// ---------- the list of the devices ----------

/// The person's devices, as a computer signed them.
nonisolated struct Roster: Decodable, Sendable {
    struct Member: Decodable, Sendable {
        let id, name, rights, seal: String
        var phone: Bool?
    }
    struct Copies: Decodable, Sendable {
        let epoch: Int
        let letters: [String: String]
        var older: [String: String]?
    }
    let workspace: String
    let number: Int
    let computers: [Member]
    var copies: Copies?

    /// The computers on it.
    var others: [Member] { computers.filter { $0.phone != true } }

    /// Nothing: nobody who has the account's key made this for this workspace. `account`: that key's public half.
    init?(_ signed: String?, workspace: String, account: Data) {
        guard let parts = signed?.split(separator: ".", omittingEmptySubsequences: false).map({ Data(b64: String($0)) }), parts.count > 1, let list = parts[0], let sig = parts[1],
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: account),
              key.isValidSignature(sig, for: toSign(sha256(Data("ensemble-link/1 across roster".utf8), list))),
              let read = try? JSONDecoder().decode(Roster.self, from: list), read.workspace == workspace else { return nil }
        self = read
    }
}

/// The keys of the copies that a list has for one device.
actor CopiesKeys {
    private var keys: [Int: SymmetricKey]
    private let workspace, writer: String
    private let copies: Roster.Copies

    /// For the device `id` with the sealing key `own`. Nothing without a letter for it. `account`: the public half of the account's key.
    init?(_ list: Roster, id: String, own: Data, account: Data) {
        guard let copies = list.copies, let letter = Data(b64: copies.letters[id]), letter.count == 80,
              let raw = NoiseLine.letter(letter, to: own, label: "ensemble-link/1 copies\n\(list.workspace)\n\(copies.epoch)") else { return nil }
        (workspace, writer, self.copies) = (list.workspace, idOf(account), copies)
        keys = [copies.epoch: SymmetricKey(data: raw)]
    }

    /// The one of an epoch. Each earlier one lies sealed under the one after it.
    func at(_ epoch: Int) async -> SymmetricKey? {
        guard epoch <= copies.epoch, keys[epoch] == nil else { return keys[epoch] }
        for earlier in stride(from: copies.epoch - 1, through: epoch, by: -1) where keys[earlier] == nil {
            guard let next = keys[earlier + 1], let sealed = Data(b64: copies.older?[String(earlier)]),
                  let raw = try? await Sealed.openAll(next, Sealed.what(workspace, earlier + 1, "key", writer, String(earlier)), [sealed]) else { return nil }
            keys[earlier] = SymmetricKey(data: raw)
        }
        return keys[epoch]
    }
}

// ---------- a sealed conversation ----------

/// What goes through the workspace between a phone and a computer: what it does to the conversation it names, which has 16 bytes as its id.
nonisolated struct Packet {
    static let open: UInt8 = 1, answer: UInt8 = 2, piece: UInt8 = 3, closed: UInt8 = 4
    let kind: UInt8
    let id, rest: Data

    init(_ kind: UInt8, _ id: Data, _ rest: Data = Data()) { (self.kind, self.id, self.rest) = (kind, id, rest) }

    init?(_ bytes: Data?) {
        guard let bytes, bytes.count >= 17 else { return nil }
        let at = bytes.startIndex
        self.init(bytes[at], Data(bytes[at + 1..<at + 17]), Data(bytes[(at + 17)...]))
    }

    var bytes: Data { Data([kind]) + id + rest }
}

/// A conversation with the computer whose sealing key is `seal`. What was changed, repeated, left out or made by somebody else opens to nothing, and
/// the conversation is over.
final class Conversation {
    static let largest = 4 * 1024 * 1024
    private static let most = 48 * 1024 // of a message in one packet
    private static let last: UInt8 = 1, bytes: UInt8 = 2

    /// For the packet that opens it.
    let first: Data
    private let line = NoiseLine()
    private var coming = Data()

    init?(_ seal: Data) {
        guard let first = line.call({ line, _ in noise_begin(line, 2) }, seal, more: 64) else { return nil }
        self.first = first
    }

    /// With the other's answer: the greeting to seal first, by which it knows who this is. Nothing: it hasn't got that computer's key.
    func answered(_ answer: Data, id: String, sign: (Data) throws -> Data) rethrows -> String? {
        guard let hash = line.call(noise_finish, answer, more: 32) else { return nil }
        return JSON.object(["v": 1, "device": .string(id), "sig": .string(try sign(toSign(hash)).b64)]).text
    }

    /// One message as the pieces to send, in their order.
    func seal(_ frame: Frame) -> [Data] {
        let (whole, kind) = switch frame {
        case .text(let words): (Data(words.utf8), UInt8(0))
        case .bytes(let bytes): (Data(bytes), Self.bytes) // from 0 on, also when it is a part of another
        }
        return stride(from: 0, to: max(whole.count, 1), by: Self.most).compactMap { at in
            let end = min(at + Self.most, whole.count)
            return line.call(noise_seal, Data([kind | (end == whole.count ? Self.last : 0)]) + whole[at..<end], more: 16)
        }
    }

    enum Opened {
        case more, whole(Frame)
    }

    /// The next piece: the message it completes, or that more of it comes; nothing when it doesn't open.
    func open(_ piece: Data) -> Opened? {
        guard let plain = line.call(noise_open, piece), let kind = plain.first else { return nil }
        coming += plain.dropFirst()
        if coming.count > Self.largest { return nil }
        if kind & Self.last == 0 { return .more }
        let whole = coming
        coming = Data()
        if kind & Self.bytes != 0 { return .whole(.bytes(whole)) }
        return String(data: whole, encoding: .utf8).map { .whole(.text($0)) }
    }
}
