import SwiftUI

// What the account's pages show, apart from how a page arranges it.

/// The first start, while this phone is connected to no computer
nonisolated enum StartPage: Equatable {
    /// Whether there are logins isn't known yet: the mark alone, for the moment that the service needs
    case nothing
    /// The logins, or why they can't be asked for, and the way on without an account
    case logins
    /// The field for a computer's number. `back`: there are logins to go back to
    case number(back: Bool)
    /// Somebody is signed in: their computers, or how they get the first
    case person
}
extension SignedIn {
    /// `without`: the person has chosen to connect without an account
    func startPage(without: Bool) -> StartPage {
        if person != nil { return .person }
        if without { return .number(back: true) }
        guard let logins else { return cantAsk == nil ? .nothing : .logins }
        return logins.isEmpty ? .number(back: false) : .logins
    }
}

/// What deleting the account takes, what it leaves, and what to know before
nonisolated struct Deleting: Equatable {
    nonisolated enum Sign { case person, logins, copies, links, rings, computers, list, boards, phone }
    nonisolated struct Part: Equatable, Identifiable {
        let sign: Sign, name, words: String
        var id: Sign { sign }
    }
    let warnings: [String], goes, stays: [Part]

    /// A computer that has been away for longer than this hasn't been there for a while
    private static let aWhile = 24 * 3600.0

    /// `has`: nothing while the service hasn't said it. `computers`: those known without it. `connected`: this phone is, to computers.
    init(_ person: Person, _ has: Has?, computers: [Has.Device], connected: Bool) {
        goes = [
            Part(sign: .person, name: A.ofYou(person), words: person.address.isEmpty ? person.name : person.address),
            Part(sign: .logins, name: A.yourLogin(person.with), words: A.yourLoginBody(person.with)),
            has?.sum.any == false ? nil : Part(sign: .copies, name: A.copiesGo, words: has.map { "\(A.both($0.sum)), \(A.size($0.copied))" } ?? ""),
            (has?.links ?? 0) > 0 ? Part(sign: .links, name: A.linksGo, words: A.linksGoBody) : nil,
            has?.devices.contains(where: \.isPhone) == true ? Part(sign: .rings, name: A.rings, words: A.ringsBody) : nil,
        ].compactMap { $0 }
        stays = [
            computers.isEmpty ? nil : Part(sign: .computers, name: A.onComputers(computers.map(\.name)), words: A.onComputersBody(devices: has?.devices.count ?? computers.count)),
            computers.isEmpty ? nil : Part(sign: .list, name: A.listStays, words: A.listStaysBody),
            has?.boards == true ? Part(sign: .boards, name: A.boardsStay, words: A.boardsStayBody) : nil,
            connected ? Part(sign: .phone, name: A.phoneStays, words: A.phoneStaysBody) : nil,
        ].compactMap { $0 }
        guard let has else {
            warnings = []
            return
        }
        let old = has.computers.filter { !$0.online && ($0.since.map { $0.timeIntervalSinceNow < -Self.aWhile } ?? true) && Has.Sum(has.copies(of: $0.id)).any }
        warnings = old.map(A.mayBeNewest) + (has.copiesOfRemoved.isEmpty ? [] : [A.removedGo(has)])
    }
}

extension View {
    /// VoiceOver says these words as soon as they stand here
    func announced(_ words: String) -> some View {
        onChange(of: words, initial: true) { AccessibilityNotification.Announcement(words).post() }
    }
    /// A title, whose letters are large already, grows to about 60 points, as the system's own do
    func asTitle() -> some View { dynamicTypeSize(...DynamicTypeSize.accessibility2) }
}
