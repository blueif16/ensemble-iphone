import SwiftUI
import WidgetKit

/// The heron that asks, as in the Inbox: somebody waits for the person
struct LiveHeron: View {
    /// `night`: with light legs, for black ground. `one`: in white, for where iOS gives the colour
    nonisolated enum Kind: String { case asks, night = "asks-night", one = "asks-one" }
    let kind: Kind
    let size: CGFloat
    init(_ kind: Kind, _ size: CGFloat) { (self.kind, self.size) = (kind, size) }

    var body: some View {
        if let its = LivePrints.whole(kind.rawValue, size) {
            its.resizable().widgetAccentedRenderingMode(.accented).frame(width: size, height: size).accessibilityHidden(true)
        }
    }
}
