import CryptoKit
import Foundation

/// One picture that an extension of the app reads without a connection, and with nothing but this, which its computer has sealed into what it said
/// (cloud/src/tickets.ts). It lies at the service as one sealed piece.
nonisolated struct Ticket: Codable, Hashable, Sendable {
    /// `from`: its path there · `key`: what opens this one file
    let ticket, from, key: String

    private static let session = {
        let its = URLSessionConfiguration.ephemeral
        its.timeoutIntervalForResource = 20 // iOS gives a notification about 30
        return URLSession(configuration: its)
    }()

    /// `page`: any address at the service. Asked for once: whatever it refuses it refuses again.
    func picture(at page: URL) async throws -> Data {
        guard let key = Data(b64: key), var place = URLComponents(url: page, resolvingAgainstBaseURL: false) else { throw LinkError(code: "failed") }
        (place.path, place.query, place.fragment) = (from, nil, nil)
        guard let url = place.url else { throw LinkError(code: "failed") }
        var asks = URLRequest(url: url, timeoutInterval: 10)
        asks.setValue("Bearer \(ticket)", forHTTPHeaderField: "authorization")
        // By the disk: whatever comes, an extension has little memory
        let (file, answer) = try await Self.session.download(for: asks)
        let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
        let piece = (answer as? HTTPURLResponse)?.statusCode == 200 && size ?? .max <= Sealed.piece ? try? Data(contentsOf: file) : nil
        // Without `defer`: Swift 6.2 takes one for the main actor's, wherever it stands
        try? FileManager.default.removeItem(at: file)
        guard let piece else { throw LinkError(code: "failed") }
        return try Sealed.open(SymmetricKey(data: key), Data(piece.prefix(Sealed.head)), 0, last: true, piece)
    }

    /// What a file of this picture is called at its end, by which iOS knows what it is
    static func ending(_ picture: Data) -> String? {
        let first = [UInt8](picture.prefix(4))
        if first.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if first == [0x89, 0x50, 0x4E, 0x47] { return "png" }
        return first == Array("GIF8".utf8) ? "gif" : nil
    }
}
