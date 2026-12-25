import CryptoKit
import Foundation

/// A photo or a file that goes along with a message, from when it is chosen until its computer has it. It lies on the phone sealed, in
/// parts, and goes up so.
nonisolated struct Parcel: Codable, Hashable, Sendable, Identifiable {
    /// By which the service and the computer know it
    var id = Data.random(16).map { String(format: "%02x", $0) }.joined()
    var name = ""
    /// What it is, or will probably be while it is made ready
    var look = Ready.Look.other
    /// The name of its picture for this phone, once there is one
    var seen: String?
    var seconds: Double?
    /// How large the file is. Nothing until it is sealed
    var bytes: Int?
    /// Made for this file alone: it opens it, and goes only to its computer, in the message
    var key = Data.random(32)
    /// With it a part can be put up without a connection to the workspace
    var ticket = Data.random(32).b64
    /// The computer it is for
    var to: String
    /// The workspace and computer that the service was told, what it has there of its parts, and until when it keeps them
    var told: String?
    var up: Set<Int> = []
    var until: Double = 0
    var error: Refused?

    // ---------- in parts ----------

    /// So many sealed pieces go up in one request: iOS wants few and large ones from an app that is closed
    static let together = 16
    static let part = together * Sealed.piece

    /// How much of it goes up
    var sealed: Int { bytes.map { $0 + Sealed.head + Sealed.pieces($0) * Sealed.tag } ?? 0 }
    var parts: Int { (sealed + Self.part - 1) / Self.part }
    func size(of part: Int) -> Int { min(Self.part, sealed - part * Self.part) }

    /// All of it is there, for this computer of this workspace
    func isThere(_ workspace: String?) -> Bool { bytes != nil && told == place(workspace) && up.count == parts && until > milliseconds() }
    func place(_ workspace: String?) -> String? { workspace.map { "\($0)/\(to)" } }

    /// How the message names it
    var named: JSON { ["file": .string(id), "key": .string(key.b64), "name": .string(name), "bytes": .number(Double(bytes ?? 0))] }

    /// Seals the file into its parts, `0`, `1` and so on in this folder, piece by piece. Gives its size.
    @concurrent func seal(_ file: URL, into folder: URL) async throws -> Int {
        // Both close when they are let go, whatever goes wrong. Without `defer`: Swift 6.2 takes one for the main actor's, wherever it stands
        let from = try FileHandle(forReadingFrom: file)
        let size = Int(try from.seekToEnd()), count = Sealed.pieces(size)
        try from.seek(toOffset: 0)
        let head = Data([UInt8(Sealed.head)]) + Data.random(Sealed.head - 1)
        let its = Sealed.key(SymmetricKey(data: key), head, "ensemble-from-phone/1\n\(id)")
        for part in 0..<(count + Self.together - 1) / Self.together {
            let out = folder.appending(path: "\(part)")
            // The system's own process reads it, also while the phone is locked
            try Data().write(to: out, options: .completeFileProtectionUntilFirstUserAuthentication)
            let into = try FileHandle(forWritingTo: out)
            for n in part * Self.together..<min(count, (part + 1) * Self.together) {
                try Task.checkCancellation()
                try autoreleasepool {
                    let plain = try from.read(upToCount: n == 0 ? Sealed.first : Sealed.next) ?? Data()
                    guard Sealed.place(n) + plain.count == (n + 1 == count ? size : Sealed.place(n + 1)) else { throw Refused(code: "failed", words: W.cantRead) }
                    try into.write(contentsOf: try Sealed.seal(its, head, n, last: n + 1 == count, plain))
                }
            }
        }
        return size
    }
}
