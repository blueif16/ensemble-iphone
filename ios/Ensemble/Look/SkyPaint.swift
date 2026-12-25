import SwiftUI

nonisolated extension Gradient.Stop {
    /// The printed sky without its clouds, from top to bottom: the website's print, and in the dark what its blue leaves of it. The widget has it too (ios/Live/).
    static let sky = [
        Self(color: Color(light: 0x84B2C2, dark: 0x243E6D), location: 0), Self(color: Color(light: 0xA6CBD2, dark: 0x3D4978), location: 0.46),
        Self(color: Color(light: 0xADCFD4, dark: 0x424B7A), location: 0.55), Self(color: Color(light: 0xCFE2E0, dark: 0x655981), location: 1),
    ]
}
