// The agents' own logos in one colour, that of the words around them, and the app's mark in its own; their paths unchanged (phone/marks/, phone/icons/).
// `ios/dev/look.mjs` compares them.
import SwiftUI

nonisolated extension Mark {
    static let pi = Mark(box: CGRect(x: 0, y: 0, width: 560, height: 560), parts: [
        Part("M420 280H280V140H0V0H420V280Z"),
        Part("M560 560H420V280H560V560Z"),
        Part("M140 560H0V140H140V280H280V420H140V560Z"),
    ])
    /// The app's own, without a tile (the page scales it by 1.2 about its middle: here its box is that much smaller)
    static let ensemble = Mark(box: CGRect(x: 39.6667, y: 39.6667, width: 176.667, height: 176.667), parts: [
        Part("M54.32 195.03Q51.5 194.01 54.22 192.74L138.06 153.55Q143.5 151.01 149.14 153.05L199.8 171.31Q204.5 173.01 199.97 175.13L117.94 213.47Q112.5 216.01 106.86 213.98z", .plain(Color(light: 0x3B3532, dark: 0xD8D0C8))),
        Part("M51.5 142.5Q51.5 138.5 55.26 139.86L112.5 160.5L112.5 160.5L53.76 187.95Q51.5 189.01 51.5 186.51z", .plain(Color(light: 0x1F1B19, dark: 0xA79E95))),
        Part("M54.32 139.52Q51.5 138.5 54.22 137.23L125.18 104.06Q130.62 101.52 136.26 103.56L186.92 121.82Q191.62 123.52 187.09 125.64L117.94 157.96Q112.5 160.5 106.86 158.46z", .plain(Color(light: 0xFFB47C, dark: 0xFFB47C))),
        Part("M51.5 86.99Q51.5 82.99 55.26 84.35L112.5 104.99L112.5 104.99L53.76 132.44Q51.5 133.5 51.5 131z", .plain(Color(light: 0xD9480A, dark: 0xD9480A))),
        Part("M54.32 84.01Q51.5 82.99 54.22 81.72L138.06 42.53Q143.5 39.99 149.14 42.02L199.8 60.29Q204.5 61.99 199.97 64.11L117.94 102.45Q112.5 104.99 106.86 102.95z", .plain(Color(light: 0xFF6A13, dark: 0xFF6A13))),
    ])
}
