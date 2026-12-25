import SwiftUI

/// The app's colours by what they mean, in light and in dark (the design's look.css; ios/dev/look.mjs compares them). Four of them
/// say something: orange is the person's turn, and of the button in that colour there is one on a screen; blue is an agent at work; green is fine;
/// red has failed or takes something away. Nothing else has a colour. `near` is the dark's, on a sheet.
nonisolated enum Paint {
    // Paper and ink
    static let paper = Color(light: 0xFBFCFC, dark: 0x141B31, near: 0x1C2542)
    /// A card, and what lies on the sky
    static let raised = Color(light: 0xFFFFFF, dark: 0x1F2847)
    /// What a finger can press or write in, and what is pressed
    static let wash = Color(light: 0xE8F0F0, dark: 0x26304F, near: 0x2A3557)
    /// The same on a card, which is lighter in the dark
    static let washOnCard = Color(light: 0xE8F0F0, dark: 0x2D3860)
    /// Where one is: the place that is open
    static let washDeep = Color(light: 0xD8E5E7, dark: 0x323E63)
    static let ink = Color(light: 0x121E20, dark: 0xFFF6E8)
    static let ink2 = Color(light: 0x4A5657, dark: 0xC8CCE0)
    static let ink3 = Color(light: 0x5D6869, dark: 0xA3A9C6)
    /// Round a picture, and what a ring has left
    static let edge = Color(light: 0x121E20, 0.1, dark: 0xFFF6E8, 0.12)
    /// Under a link's words, a dot in a list, a switch that is off
    static let rule = Color(light: 0x7F8B8C, dark: 0x7E87AB)

    // What a colour says
    static let you = Color(light: 0xFF7A2B, dark: 0xFF7A2B)
    static let onYou = Color(light: 0x1F1B19, dark: 0x1F1B19)
    /// Words and thin lines in the person's colour
    static let youInk = Color(light: 0xB04207, dark: 0xFFB07A)
    static let work = Color(light: 0x354D9D, dark: 0xAEBEFF)
    static let done = Color(light: 0x0F774E, dark: 0x86DDB0)
    static let fail = Color(light: 0xB42336, dark: 0xFF9D95)
    static let on = Color(light: 0x1F8F61, dark: 0x1F8F61)

    // What lies over the page, and the table a draft is looked at on
    static let glass = Color(light: 0xFFFFFF, 0.74, dark: 0x2C365A, 0.76)
    static let glassEdge = Color(light: 0xFFFFFF, 0.8, dark: 0xFFF6E8, 0.14)
    static let stage = Color(light: 0x10181A, dark: 0x090D1B)
    /// Behind what stands on a picture: its length, its play button
    static let overPicture = Color(light: 0x10181A, 0.72, dark: 0x10181A, 0.72)
}

/// `Color.ink`, `.foregroundStyle(.ink)`
nonisolated extension ShapeStyle where Self == Color {
    static var paper: Color { Paint.paper }
    static var raised: Color { Paint.raised }
    static var wash: Color { Paint.wash }
    static var washOnCard: Color { Paint.washOnCard }
    static var washDeep: Color { Paint.washDeep }
    static var ink: Color { Paint.ink }
    static var ink2: Color { Paint.ink2 }
    static var ink3: Color { Paint.ink3 }
    static var edge: Color { Paint.edge }
    static var rule: Color { Paint.rule }
    static var you: Color { Paint.you }
    static var onYou: Color { Paint.onYou }
    static var youInk: Color { Paint.youInk }
    static var work: Color { Paint.work }
    static var done: Color { Paint.done }
    static var fail: Color { Paint.fail }
    static var on: Color { Paint.on }
    static var glass: Color { Paint.glass }
    static var glassEdge: Color { Paint.glassEdge }
    static var stage: Color { Paint.stage }
    static var overPicture: Color { Paint.overPicture }
}
