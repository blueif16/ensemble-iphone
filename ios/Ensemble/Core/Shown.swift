import Foundation

/// How a phone shows what an agent put in the middle of a chat (`shown` in phone/shown.js)
nonisolated extension Shown {
    enum Look: Hashable, Sendable {
        case film
        case pictures([String])
        case text
        /// `home`: an address that only means something on the computer itself
        case page(URL, home: Bool)
        /// It can only be opened on its computer.
        case other
    }

    var look: Look {
        if show.range(of: #"^https?://"#, options: [.regularExpression, .caseInsensitive]) != nil {
            guard let url = URL(string: show), let host = url.host(), !host.isEmpty else { return .other }
            return .page(url, home: Self.isHome(host.lowercased()))
        }
        if Kinds.isFilm(show, view: view) { return .film }
        if !pictures.isEmpty { return .pictures(pictures) }
        if Kinds.isPicture(show) { return .pictures([show]) }
        return Kinds.isText(show, view: view) ? .text : .other
    }

    // This computer, one in the same house, or a bare address
    private static func isHome(_ host: String) -> Bool {
        !host.contains(".") || host.contains(":") || host.allSatisfy { $0 == "." || ("0"..."9").contains($0) } || [".local", ".localhost", ".lan", ".home", ".internal"].contains(where: host.hasSuffix)
    }

    /// The two lines of its row, for all but films and pictures. `computer`: that one's name in a sentence (`Computer.called`)
    func row(_ computer: String) -> (title: String, line: String) {
        let note = note ?? ""
        switch look {
        case .text: return (note.isEmpty ? W.aText : note, W.read)
        case .page(let url, let home):
            let usual = url.scheme?.lowercased() == "https" ? 443 : 80
            let name = (url.host() ?? "").lowercased()
            let host = (name.contains(":") ? "[\(name)]" : name) + (url.port.flatMap { $0 == usual ? nil : ":\($0)" } ?? "")
            let its = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let rest = (its?.percentEncodedPath).flatMap { $0.isEmpty ? nil : $0 } ?? "/"
            let place = rest + (its?.percentEncodedQuery.map { "?\($0)" } ?? "") + (its?.percentEncodedFragment.map { "#\($0)" } ?? "")
            return (note.isEmpty ? host : note, home ? W.pageAtHome(computer) : note.isEmpty ? place : host)
        default: return (note.isEmpty ? W.somethingShown : note, W.notHere(computer))
        }
    }
}
