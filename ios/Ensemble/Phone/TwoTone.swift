import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

nonisolated extension Color {
    /// One colour in light and one in dark, as `0xRRGGBB`, each with how much of it is there. `near`: in the dark, on what has risen over the page. The
    /// system says of a sheet that it has, and what lies nearer is a little lighter.
    init(light: UInt32, _ inLight: Double = 1, dark: UInt32, _ inDark: Double = 1, near: UInt32? = nil) {
        nonisolated func part(_ hex: UInt32, _ shift: UInt32) -> CGFloat { CGFloat((hex >> shift) & 255) / 255 }
        #if os(iOS)
        self.init(uiColor: UIColor { traits in
            let night = traits.userInterfaceLevel == .elevated ? near ?? dark : dark
            let (hex, alpha) = traits.userInterfaceStyle == .dark ? (night, inDark) : (light, inLight)
            return UIColor(red: part(hex, 16), green: part(hex, 8), blue: part(hex, 0), alpha: alpha)
        })
        #else
        self.init(nsColor: NSColor(name: nil) { look in
            let (hex, alpha) = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? (dark, inDark) : (light, inLight)
            return NSColor(srgbRed: part(hex, 16), green: part(hex, 8), blue: part(hex, 0), alpha: alpha)
        })
        #endif
    }
}
