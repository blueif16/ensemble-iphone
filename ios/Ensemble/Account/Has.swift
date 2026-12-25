import Foundation

// What the service has of the person, as it answers `GET /v1/account` (sign-in.md, section 7). A field that doesn't fit its kind is left out
// and never fails the whole, as in Core's models.

/// Who is signed in
nonisolated struct Person: Equatable, Sendable {
    let name, address: String
    /// The picture itself
    let picture: Data?
    /// "Apple", "Google", "GitHub": what they signed in with
    let with: [String]
    let since: Date?

    init?(_ v: JSON?) {
        guard let v, let name = v["name"]?.string else { return nil }
        address = v["address"]?.string ?? ""
        self.name = name.isEmpty ? address : name
        picture = v["picture"]?.string.flatMap { its in
            guard its.hasPrefix("data:"), let from = its.range(of: ";base64,") else { return nil }
            return Data(base64Encoded: String(its[from.upperBound...]))
        }
        with = (v["with"]?.list ?? []).compactMap(\.string).map { Login(rawValue: $0.lowercased())?.name ?? $0 }
        since = v["since"]?.at
    }

    /// What stands in place of a picture
    var letter: String { name.first.map { String($0).uppercased() } ?? "" }
}

nonisolated enum Login: String, CaseIterable, Sendable {
    case apple, google, github
    var name: String {
        switch self {
        case .apple: "Apple"
        case .google: "Google"
        case .github: "GitHub"
        }
    }
}

nonisolated struct Has: Equatable, Sendable {
    nonisolated struct Device: Equatable, Sendable, Identifiable {
        let id, name: String
        let isPhone: Bool
        let added: Date?
        let online: Bool
        /// Since when it is away
        let since: Date?
    }
    nonisolated struct File: Equatable, Sendable {
        let bytes: Double
        /// When it goes. Nothing: it waits for an answer
        let until: Date?
        /// The person chose to keep it there
        let stays: Bool
        /// All of it has arrived
        let whole: Bool
    }
    nonisolated struct Going: Equatable, Sendable { let at: Date, n: Int }
    /// What one computer wrote there, also one that was removed since
    nonisolated struct Copies: Equatable, Sendable {
        let writer: String
        let chats: Int, bytes: Double, last: Date?, goes: [Going], stay: Int
        let files: [File]
        var isEmpty: Bool { chats == 0 && files.isEmpty }
    }

    let person: Person
    let devices: [Device]
    let cloud: [Copies]
    /// How much the cloud holds for one person, once the service has such a limit
    let limit: Double?
    /// How much of that is used, in bytes, and how much of it the sealed copies are
    let used, copied: Double
    /// Their links to look and comment, and whether there are boards that they share
    let links: Int, boards: Bool

    init?(_ v: JSON?) {
        guard let v, let person = Person(v["person"]) else { return nil }
        self.person = person
        devices = (v["devices"]?.list ?? []).compactMap { Device($0) }
        cloud = (v["cloud"]?.list ?? []).compactMap { Copies($0) }
        limit = v["limit"]?.number
        nonisolated func used(_ what: String) -> Double { v["used"]?[what]?.number ?? 0 }
        copied = used("chats") + used("files")
        self.used = copied + used("boards") + used("phones")
        links = v["shared"]?["links"]?.list?.count ?? 0
        boards = v["shared"]?["boards"]?["all"]?.list?.contains { $0["by"] == .null } ?? false
    }

    var computers: [Device] { devices.filter { !$0.isPhone } }
    func device(_ id: String) -> Device? { devices.first { $0.id == id } }
    func copies(of id: String) -> [Copies] { cloud.filter { $0.writer == id } }
    /// From computers that aren't among the devices any more
    var copiesOfRemoved: [Copies] { cloud.filter { device($0.writer) == nil && !$0.isEmpty } }
    var sum: Sum { Sum(cloud) }

    /// What there is from these computers together
    nonisolated struct Sum: Equatable, Sendable {
        let chats: Int, files: [File], inChats: Double, inFiles: Double, last: Date?
        var bytes: Double { inChats + inFiles }
        var any: Bool { chats + files.count > 0 }
        var isOne: Bool { chats + files.count == 1 }
        init(_ from: [Copies]) {
            files = from.flatMap(\.files)
            chats = from.reduce(0) { $0 + $1.chats }
            inChats = from.reduce(0) { $0 + $1.bytes }
            inFiles = files.reduce(0) { $0 + $1.bytes }
            last = from.compactMap(\.last).max()
        }
    }
}

nonisolated extension Has.Device {
    init?(_ v: JSON) {
        guard let id = v["id"]?.string, let name = v["name"]?.string else { return nil }
        self.init(id: id, name: name, isPhone: v["kind"]?.string == "phone", added: v["added"]?.at, online: v["online"]?.bool ?? false, since: v["since"]?.at)
    }
    /// A computer as the answer to a sign-in has it, without an id
    init?(computer v: JSON, id: String) {
        guard let name = v["name"]?.string else { return nil }
        self.init(id: id, name: name, isPhone: false, added: nil, online: v["online"]?.bool ?? false, since: v["since"]?.at)
    }
}

nonisolated extension Has.Copies {
    init?(_ v: JSON) {
        guard let writer = v["writer"]?.string else { return nil }
        let its = v["chats"]
        self.init(
            writer: writer, chats: its?["n"]?.int ?? 0, bytes: its?["bytes"]?.number ?? 0, last: its?["last"]?.at,
            goes: (its?["goes"]?.list ?? []).compactMap { one in one[0]?.at.flatMap { at in one[1]?.int.map { .init(at: at, n: $0) } } },
            stay: its?["stay"]?.int ?? 0, files: (v["files"]?.list ?? []).compactMap { Has.File($0) })
    }
}

nonisolated extension Has.File {
    /// The largest whole number of JavaScript's: a file that is kept there has it as its end (cloud/account/page.js, `stays`)
    private static let always = 9_007_199_254_740_991.0
    init?(_ v: JSON) {
        guard let bytes = v["bytes"]?.number else { return nil }
        let until = v["until"]?.number
        self.init(bytes: bytes, until: until == Self.always ? nil : v["until"]?.at, stays: until == Self.always, whole: v["whole"]?.bool ?? false)
    }
}

private nonisolated extension JSON {
    /// A time in milliseconds
    var at: Date? { number.map { Date(timeIntervalSince1970: $0 / 1000) } }
}
