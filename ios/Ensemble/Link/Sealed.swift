import CryptoKit
import Foundation

/// How the copies in the cloud are opened (cloud-copies.md, sections 3 and 4), as phone/link/sealed.js, and how a file goes up from here
/// (Send/Parcel.swift). Every one is sealed on the device it comes from, in Google's format AES256-GCM-HKDF-1MB: a header of 40 bytes, then pieces of
/// exactly 1 MiB, each opened alone. A piece that was changed, moved, cut or taken from another thing doesn't open. The computer's half is
/// crates/ensemble-link/src/copies.rs.
nonisolated enum Sealed {
    static let piece = 1 << 20
    static let head = 40
    static let tag = 16
    /// What the first piece holds, and what each other one does.
    static let first = piece - head - tag
    static let next = piece - tag

    /// How many pieces a content of this size has.
    static func pieces(_ size: Int) -> Int { size <= first ? 1 : 1 + (size - first + next - 1) / next }
    /// Where in the content piece `n` begins.
    static func place(_ n: Int) -> Int { n > 0 ? first + (n - 1) * next : 0 }

    /// What a sealed thing is, which goes into its key. `kind`: `piece` (a row), `file` or `key`; `writer`: the device that sealed it.
    static func what(_ workspace: String, _ epoch: Int, _ kind: String, _ writer: String, _ id: String) -> String {
        ["ensemble-copies/1", workspace, String(epoch), kind, writer, id].joined(separator: "\n")
    }

    /// The key of one thing, from its header (the first 40 bytes of its first piece).
    static func key(_ key: SymmetricKey, _ head: Data, _ what: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: key, salt: Data(head.dropFirst().prefix(32)), info: Data(what.utf8), outputByteCount: 32)
    }

    /// What piece `n` holds. `last`: it is the thing's last one. Throws when it was changed, or isn't this piece of this thing.
    static func open(_ thingKey: SymmetricKey, _ head: Data, _ n: Int, last: Bool, _ sealed: Data) throws -> Data {
        let its = n > 0 ? sealed : sealed.dropFirst(Self.head)
        return try AES.GCM.open(.init(nonce: nonce(head, n, last), ciphertext: its.dropLast(tag), tag: its.suffix(tag)), using: thingKey)
    }

    /// Piece `n` as `open` takes it. `head`: a byte that says how long it is, then random ones, made for this content alone.
    static func seal(_ thingKey: SymmetricKey, _ head: Data, _ n: Int, last: Bool, _ plain: Data) throws -> Data {
        let its = try AES.GCM.seal(plain, using: thingKey, nonce: nonce(head, n, last))
        return (n > 0 ? Data() : head) + its.ciphertext + its.tag
    }

    private static func nonce(_ head: Data, _ n: Int, _ last: Bool) throws -> AES.GCM.Nonce {
        var iv = Data(head.dropFirst(33).prefix(7))
        withUnsafeBytes(of: UInt32(n).bigEndian) { iv.append(contentsOf: $0) }
        iv.append(last ? 1 : 0)
        return try AES.GCM.Nonce(data: iv)
    }

    /// A whole content out of all its pieces.
    @concurrent static func openAll(_ key: SymmetricKey, _ what: String, _ sealed: [Data]) async throws -> Data {
        let head = Data(sealed.first?.prefix(Self.head) ?? Data())
        guard head.count == Self.head else { throw LinkError(code: "failed") }
        let thingKey = Self.key(key, head, what)
        var whole = Data(capacity: sealed.reduce(0) { $0 + $1.count })
        for (n, piece) in sealed.enumerated() { whole += try open(thingKey, head, n, last: n + 1 == sealed.count, piece) }
        return whole
    }
}
