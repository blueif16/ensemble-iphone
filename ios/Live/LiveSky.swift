import SwiftUI

/// The Inbox's printed sky (Ensemble/Look/Sky.swift) behind what waits for the person, cut to a card or a widget. In the dark it is night.
struct LiveSky: View {
    /// A row of clouds: how wide it is and how far it goes out at the left, both in the room's widths, and how many points down it begins
    nonisolated struct Clouds: Hashable {
        let name: String
        let wide, out, top: CGFloat
    }
    let clouds: [Clouds]
    /// Nothing waits: at night the moon is there then
    var isClear = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            let room = geometry.size, night = scheme == .dark
            ZStack(alignment: .topLeading) {
                LinearGradient(stops: Gradient.Stop.sky, startPoint: .top, endPoint: .bottom)
                if night { seen("stars", width: 440, left: room.width / 2 - 220, top: 0, room) }
                ForEach(clouds, id: \.self) { seen(night ? "\($0.name)-dark" : $0.name, width: room.width * $0.wide, left: -room.width * $0.out, top: $0.top, room) }
                if night, isClear, let moon = LivePrints.whole("moon", 34) {
                    moon.resizable().frame(width: 34, height: 34).rotationEffect(.degrees(24)).position(x: room.width - 39, y: room.height - 51)
                }
                LivePrints.grain?.resizable(resizingMode: .tile)
            }
            .frame(width: room.width, height: room.height, alignment: .topLeading).clipped()
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func seen(_ name: String, width: CGFloat, left: CGFloat, top: CGFloat, _ room: CGSize) -> some View {
        if let its = LivePrints.seen(name, width: width, left: left, top: top, in: room) {
            its.picture.resizable().frame(width: its.at.width, height: its.at.height).offset(x: its.at.minX, y: its.at.minY)
        }
    }
}
