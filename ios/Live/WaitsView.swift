#if os(iOS)
import SwiftUI
import WidgetKit

/// The widget wherever it stands: it takes the room, the colours that iOS allows there, and what may be named there
struct WaitsView: View {
    let entry: WaitsEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var hasGround
    @Environment(\.redactionReasons) private var hidden
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shown = entry.shown, isSmall = family == .systemSmall
        // The lock screen, and StandBy, which takes the ground away, are seen by whoever passes. On the Home Screen the phone was unlocked, and where iOS shows that
        // widget on a locked phone it has a switch of its own, which says so here (Settings, Face ID & Passcode).
        let newest = hidden.contains(.privacy) ? nil : shown.named(seenLocked: isAccessory || !hasGround)
        let way: WaitsHome.Way = mode != .fullColor ? .one : hasGround ? .sky : .black
        Group {
            switch family {
            case .accessoryCircular: WaitsRound(shown: shown)
            case .accessoryRectangular: WaitsLines(shown: shown, newest: newest)
            case .accessoryInline: Label { Text(shown.says) } icon: { Image("inbox") }
            default: WaitsHome(shown: shown, newest: newest, picture: entry.picture, isSmall: isSmall, way: way).environment(\.colorScheme, way == .sky ? scheme : .dark)
            }
        }
        .containerBackground(for: .widget) { if !isAccessory { WaitsHome.sky(shown.count, isSmall: isSmall) } }
        .widgetURL((isSmall && shown.count == 1 ? URL.inApp(newest?.open) : nil) ?? URL.inApp("#/inbox"))
    }

    private var isAccessory: Bool { [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(family) }
}
#endif
