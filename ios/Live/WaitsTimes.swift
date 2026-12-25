import ImageIO
import SwiftUI
import WidgetKit

/// What the widget shows at one time
nonisolated struct WaitsEntry: TimelineEntry {
    let date: Date
    var shown: WaitsShown
    /// The newest one's, small
    var picture: Image?
}

/// Where the widget's contents come from: the folder that the app and this share, after the service was asked whether something changed. iOS runs this when
/// the service has told Apple so, when the app says that it has something newer, and by itself after an hour, for a phone that Apple didn't reach.
nonisolated struct WaitsTimes: TimelineProvider {
    /// How large its picture is drawn at most, in points
    static let picture: CGFloat = 170

    func placeholder(in context: Context) -> WaitsEntry { WaitsEntry(date: .now, shown: .example) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (WaitsEntry) -> Void) {
        let shown = LiveFolder.shared.map { WaitsShown($0) }
        // In the list of widgets it stands before it has ever been told anything
        completion(WaitsEntry(date: .now, shown: shown.flatMap { $0.count == nil ? nil : $0 } ?? (context.isPreview ? .example : WaitsShown())))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<WaitsEntry>) -> Void) {
        let hasPicture = [.systemSmall, .systemMedium].contains(context.family)
        Task {
            var entry = WaitsEntry(date: .now, shown: WaitsShown())
            if let folder = LiveFolder.shared {
                await WaitsShown.ask(folder, Self.get)
                entry.shown = WaitsShown(folder)
                if hasPicture { entry.picture = await WaitsShown.picture(folder, entry.shown.newest?.picture).flatMap(Self.small) }
            }
            completion(Timeline(entries: [entry], policy: .after(.now + 3600)))
        }
    }

    private static let session = URLSession(configuration: .ephemeral)
    private static func get(_ ask: URLRequest) async throws -> (Data, Int) {
        let (data, answer) = try await session.data(for: ask)
        return (data, (answer as? HTTPURLResponse)?.statusCode ?? 0)
    }

    // Never read out whole: iOS gives a widget little memory, and refuses one whose pictures are larger than itself
    private static func small(_ picture: Data) -> Image? {
        CGImageSourceCreateWithData(picture as CFData, [kCGImageSourceShouldCache: false] as CFDictionary).flatMap { LivePrints.small($0, Self.picture) }
    }
}

/// iOS has given the widget an address at Apple. Only the app has a connection to say so: it reads the address at its next opening (Live/AppleLive.swift), and
/// until then the widget is drawn anew by itself. iOS gives an address only to a widget that names one of these.
@available(macOS 26.0, *)
nonisolated struct WaitsAddress: WidgetPushHandler {
    func pushTokenDidChange(_ pushInfo: WidgetPushInfo, widgets: [WidgetInfo]) {}
}
