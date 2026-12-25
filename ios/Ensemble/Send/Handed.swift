import Foundation

/// What the app and its share sheet (Share/) leave for each other, in the folder that both can read: the app, where one can send to; the sheet, what was
/// shared. Like all the app keeps it is closed until the phone was unlocked once after it started, and out of the backup.
nonisolated struct Handed: Sendable {
    /// Where one can send to. There is none while the phone isn't connected
    nonisolated struct To: Codable, Sendable {
        nonisolated struct Computer: Codable, Hashable, Sendable, Identifiable {
            let id: String
            var name: String
            var takes = Takes()
        }
        nonisolated struct Chat: Codable, Hashable, Sendable, Identifiable {
            let id: String
            var title, agent, computer: String
        }
        /// The workspace, and where it is
        var account: String
        var service: URL
        /// Whether this phone may take part
        var may: Bool
        /// Whether the service takes files at all: it said last that nobody is signed in on these devices
        var isSignedOut = false
        var computers: [Computer]
        /// The last ones, the newest first
        var chats: [Chat]
    }

    /// What was shared, with its files beside it, each in a folder of its own, since two may have one name
    nonisolated struct Message: Codable, Sendable {
        /// Of the folder, and of the message on its way
        var id = UUID().uuidString.lowercased()
        var account, computer: String
        /// Nothing for a new one
        var chat: String?
        var words: String
        /// `0/IMG_2041.HEIC`
        var files: [String]
    }

    let folder: URL

    /// `GroupFolder` in the Info.plist of both. A trial on a Mac has none
    static let group = Bundle.main.object(forInfoDictionaryKey: "GroupFolder") as? String
    static var shared: Handed? {
        group.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }.map { Handed(folder: $0.appending(path: "Shared")) }
    }
    /// The sheet asks iOS with a request under this name to start the app behind the others
    static let session = "\(group ?? "").shared"

    // ---------- where one can send to ----------

    private var list: URL { folder.appending(path: "to") }
    var to: To? {
        get { (try? Data(contentsOf: list)).flatMap { try? JSONDecoder().decode(To.self, from: $0) } }
        nonmutating set {
            guard let newValue else { return _ = try? FileManager.default.removeItem(at: list) }
            begin()
            try? JSONEncoder().encode(newValue).write(to: list, options: Self.closed)
        }
    }

    // ---------- what was shared ----------

    /// Where files are put until the person has pressed Send
    func half(_ id: String) -> URL { folder.appending(path: "\(id).half") }
    func whole(_ id: String) -> URL { folder.appending(path: id) }

    func begin() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var place = folder, its = URLResourceValues()
        its.isExcludedFromBackup = true
        try? place.setResourceValues(its)
    }

    /// The name comes last, so the app never finds half of it
    func send(_ message: Message) throws {
        try JSONEncoder().encode(message).write(to: half(message.id).appending(path: "message"), options: Self.closed)
        try FileManager.default.moveItem(at: half(message.id), to: whole(message.id))
    }

    /// All that waits here, the oldest first
    var messages: [Message] {
        its.filter { $0.pathExtension.isEmpty }.sorted { Self.made($0) < Self.made($1) }
            .compactMap { (try? Data(contentsOf: $0.appending(path: "message"))).flatMap { try? JSONDecoder().decode(Message.self, from: $0) } }
    }

    /// What a sheet left that iOS ended before anybody pressed Send
    func sweep() {
        for one in its where one.pathExtension == "half" && Self.made(one) < .now - 3600 { try? FileManager.default.removeItem(at: one) }
    }

    func remove(_ id: String) { try? FileManager.default.removeItem(at: whole(id)) }
    func clear() { try? FileManager.default.removeItem(at: folder) }

    private var its: [URL] { (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? [] }
    private static func made(_ file: URL) -> Date { (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast }

    static let closed: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    /// Copies a file by its address, never through memory. On one disk it takes no room of its own either
    static func copy(_ file: URL, into folder: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let to = folder.appending(path: file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: to)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: to.path)
        return to
    }
}

/// How much a computer takes with one message
nonisolated struct Takes: Codable, Hashable, Sendable {
    /// Bytes of one file
    var each = 1 << 30
    var count = 10

    func fits(_ file: URL) -> Bool { (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { $0 <= each } ?? false }
    /// What is said of one that is larger
    func tooLarge(_ name: String) -> String { W.tooLarge(name, ByteCountFormatter.string(fromByteCount: Int64(each), countStyle: .binary)) }
}

/// How a photo or a file stands on its way
nonisolated enum FileState: Hashable, Sendable {
    case making
    /// How much of it is up, 0 to 99
    case going(Int)
    case there
    case bad(String)
}
