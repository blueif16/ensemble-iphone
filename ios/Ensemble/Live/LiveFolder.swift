import CryptoKit
import Foundation

// What the app and its extension for the lock screen and the widget (ios/Live/) have in common: the key that opens what the computers seal for both, and
// the folder that it lies in. A Live Activity is drawn while the phone is locked, by a program that the Keychain is closed to, so the key is a file, which
// iOS keeps closed only until the phone was unlocked once after it started. Whoever gets at the files of a phone since then can read with it what stood
// on its lock screen, and nothing else of the person's.

/// The key, and what goes with it. New ones are made each time the person turns something of this on, and these are thrown away when they turn it off.
nonisolated struct LiveKeys: Codable, Equatable {
    /// What was sealed: a run for the lock screen, what waits for the widget, or the picture of the newest one, by the widget itself
    enum Kind: String { case run, waits, picture }

    let key: Data
    /// What the widget shows the service instead of a name. The service has its digest alone
    let reads: String
    /// Where the widget asks what waits. Nothing before the service has said that it knows `reads`
    var asks: URL?
    /// What waits may be named on a locked phone too, as in the person's notifications
    var isOpen = false
    /// How many days what the computers showed may stay here, and none: a number alone may
    var days = 0

    init() { (key, reads) = (.random(32), Data.random(32).b64) }

    var digest: String { Data(SHA256.hash(data: Data(reads.utf8))).b64 }

    /// `of`: the run's number, the computer that it is from, or where the picture lies. Moved to another it doesn't open
    private static func about(_ kind: Kind, _ of: String) -> Data { Data("ensemble-live/1\n\(kind.rawValue)\n\(of)".utf8) }

    func open(data sealed: Data, _ kind: Kind, _ of: String) -> Data? {
        (try? AES.GCM.SealedBox(combined: sealed)).flatMap { try? AES.GCM.open($0, using: SymmetricKey(data: key), authenticating: Self.about(kind, of)) }
    }
    func open<Its: Decodable>(_ sealed: String, _ kind: Kind, _ of: String) -> Its? {
        Data(b64: sealed).flatMap { open(data: $0, kind, of) }.flatMap { try? JSONDecoder().decode(Its.self, from: $0) }
    }

    /// What is written here for the widget is sealed as a computer does it, so that all of it is gone with the key
    func seal(data: Data, _ kind: Kind, _ of: String) -> Data? {
        (try? AES.GCM.seal(data, using: SymmetricKey(data: key), authenticating: Self.about(kind, of)))?.combined
    }
    func seal(_ its: some Encodable, _ kind: Kind, _ of: String) -> String? { (try? JSONEncoder().encode(its)).flatMap { seal(data: $0, kind, of)?.b64 } }
}

/// The files of it. A trial has a folder of its own.
nonisolated struct LiveFolder {
    /// `service`, `app`: what waits, as each of them said it last. `picture`: the newest one's
    enum File: String { case keys, service, app, picture }

    let place: URL

    /// In the app's group, `GroupFolder` in the Info.plist of both
    static var shared: LiveFolder? {
        (Bundle.main.object(forInfoDictionaryKey: "GroupFolder") as? String)
            .flatMap(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:)).map { LiveFolder(place: $0.appending(path: "Live")) }
    }

    var keys: LiveKeys? { read(.keys) }

    func data(_ file: File) -> Data? { try? Data(contentsOf: place.appending(path: file.rawValue)) }
    func read<Its: Decodable>(_ file: File) -> Its? { data(file).flatMap { try? JSONDecoder().decode(Its.self, from: $0) } }

    func write(_ file: File, data: Data) throws {
        var place = place
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        var its = URLResourceValues()
        its.isExcludedFromBackup = true
        try place.setResourceValues(its)
        try data.write(to: place.appending(path: file.rawValue), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func write(_ file: File, _ its: some Encodable) throws { try write(file, data: JSONEncoder().encode(its)) }

    func remove(_ file: File) { try? FileManager.default.removeItem(at: place.appending(path: file.rawValue)) }
    func clear() { try? FileManager.default.removeItem(at: place) }
}

nonisolated extension URL {
    /// Where a tap leads in the app. `open`: an address as the computers write it, `#/chat/…`. The first slash has to be there: right behind the colon
    /// Foundation takes a `#` for a letter like any other and writes `%23`, which leads nowhere
    static func inApp(_ open: String?) -> URL? { open.flatMap { $0.hasPrefix("#/") ? URL(string: "ensemble:/\($0)") : nil } }
    static let inbox = inApp("#/")
}
