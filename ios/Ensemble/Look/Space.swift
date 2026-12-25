import CoreFoundation

// Every distance, corner and size the app has, in points. They stay as they are when the person's text grows: only the letters grow.

/// How far things stand from each other. What isn't here is a multiple of eight.
nonisolated enum Space {
    /// From the screen's edge to the words, on every page and in every sheet
    static let edge: CGFloat = 24
    /// From the screen's edge to what floats: the places, the pill, the round buttons, a chat's box
    static let float: CGFloat = 16
    /// From the screen's edge to a card, and between the buttons that belong together
    static let card: CGFloat = 8
    /// Inside a card, from its edge to its words
    static let inside: CGFloat = 16
    /// Between a mark and its words, in a row
    static let beside: CGFloat = 12
}

/// How round a corner is
nonisolated enum Radius {
    /// A card, a sheet, the leaf a draft lies on
    static let card: CGFloat = 32
    /// A button, whatever its height
    static let button: CGFloat = 28
    /// A box that is written in, a menu
    static let box: CGFloat = 26
    /// A picture on a page, an answer to pick
    static let picture: CGFloat = 20
    /// A digit's cell
    static let cell: CGFloat = 14
    /// A small picture in a row
    static let thumb: CGFloat = 12
}

/// How large a thing is that has one size everywhere
nonisolated enum Size {
    /// The least a finger is given
    static let touch: CGFloat = 44
    /// An icon, one inside a button, an agent's mark, and the ring round it
    static let icon: CGFloat = 24, inButton: CGFloat = 22, mark: CGFloat = 22, ring: CGFloat = 40
    /// The places and New beside them, the pill over them
    static let places: CGFloat = 62, pill: CGFloat = 58
    static let thumb = CGSize(width: 96, height: 54)
    /// How wide a page's column is at most, where the screen is wider than a phone
    static let column: CGFloat = 640
}
