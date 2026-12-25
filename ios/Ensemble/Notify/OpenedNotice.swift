import Foundation

/// What a notification has to say when it is opened, beside its title, its text and its picture. The extension that opens the sealed one (Notices/) leaves it on
/// it for the extension that draws it (NoticeAnswers/), which has no keys and can't read the computer's own words.
nonisolated struct OpenedNotice: Codable, Hashable {
    /// How many of the lines say what is asked, from the first on: what follows explains it. None: the last one says it, and the others lead to it
    var asks: Int?
    /// What follows is the command, or the files, that a permission is for
    var isCommand = false
    /// It goes on, and there was no room for all of it
    var isCut = false
    var isFilm = false
    /// A question's, each with its id and its words
    var choices: [[String]] = []
    /// More than one may be chosen
    var several = false
}

nonisolated extension OpenedNotice {
    private static let place = "opened"

    init?(_ info: [AnyHashable: Any]) {
        guard let data = info[Self.place] as? Data, let its = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = its
    }

    func put(on info: inout [AnyHashable: Any]) { info[Self.place] = try? JSONEncoder().encode(self) }

    nonisolated struct Parts: Hashable { var before, asked, after: String }

    /// The text, from top to bottom
    func parts(_ text: String) -> Parts {
        let lines = text.components(separatedBy: "\n")
        let from = asks == nil ? lines.count - 1 : 0, to = asks.map { min(max($0, 1), lines.count) } ?? lines.count
        nonisolated func all(_ its: ArraySlice<String>) -> String { its.joined(separator: "\n") }
        return Parts(before: all(lines[..<from]), asked: all(lines[from..<to]), after: all(lines[to...]))
    }
}

/// How the page of a permission stands on the screen. Allow stands under it only while all of it is before the person at once. iOS may let them scroll to the rest
/// of a page that is higher, but nothing makes them.
nonisolated struct PermissionRoom: Hashable {
    /// All of it can be seen
    let isWhole: Bool
    /// It can't: the command ends where the room does, and the page says so
    let isShort: Bool
    /// How high the page may be
    let most: CGFloat

    /// `needs`: how high the page is with all of it · `has`: how high iOS has made it · `settled`: it has had its time to make it as high as was asked ·
    /// `screen`: how high that is, as the phone is held · `grown`: how much larger the person's letters are than usual
    init(needs: CGFloat, has: CGFloat, settled: Bool, screen: CGFloat, grown: CGFloat) {
        // What is iOS's own: the clock's line, the bottom edge and the gaps, and with the letters grow the app's name and the two buttons. Counted from the drawing, rather
        // too much than too little
        let free = screen - 110 - 150 * grown
        isWhole = needs > 0 && needs <= free && needs <= has + 1 // iOS rounds
        isShort = !isWhole && (settled || needs > free)
        most = max(free, 200 * grown)
    }
}
