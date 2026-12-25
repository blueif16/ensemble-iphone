#if os(iOS)
import SwiftUI
import WidgetKit

/// How much waits for the person, and the newest of it
struct WaitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WaitsShown.widget, provider: WaitsTimes()) { WaitsView(entry: $0) }
            .configurationDisplayName(W.widgetName).description(W.widgetBody)
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
            .contentMarginsDisabled().pushHandler(WaitsAddress.self)
    }
}
#endif
