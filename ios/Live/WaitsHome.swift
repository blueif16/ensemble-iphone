import SwiftUI
import WidgetKit

/// What waits, on the Home Screen and in StandBy: the Inbox seen from outside. How much, the heron that asks, and the newest thing on a card, large, instead of a
/// list, which is the app's.
struct WaitsHome: View {
    /// The app's own colours on its sky · on StandBy's black · in the one colour that iOS makes of it on a tinted or clear Home Screen
    nonisolated enum Way { case sky, black, one }

    let shown: WaitsShown
    /// Nothing where it may not be named
    let newest: WaitsOn.Newest?
    let picture: Image?
    let isSmall: Bool
    let way: Way

    var body: some View {
        Group {
            if let newest {
                Group {
                    if isSmall { Text("\(shown.count ?? 0)").letters(.title, 44, line: 1, close: -0.035, grows: .largeTitle).accessibilityLabel(shown.says) } else {
                        Text(shown.says).typed(.head).minimumScaleFactor(0.8).padding(.trailing, 80).padding(.top, 2)
                    }
                }
                .lineLimit(1).padding(.leading, 16).padding(.top, 13).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .bottom) { card(newest).padding(8) }
            } else { alone }
        }
        .foregroundStyle(.ink).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    // ---------- the newest one ----------

    @ViewBuilder private func card(_ its: WaitsOn.Newest) -> some View {
        let shadow = way == .sky ? Color(light: 0x121E20, 0.12, dark: 0x040712, 0.3) : .clear
        let whole = leaf(its).background { ContainerRelativeShape().fill(ground).shadow(color: shadow, radius: 7, y: 4) }
            .accessibilityElement(children: .ignore).accessibilityLabel([its.title, its.words].filter { !$0.isEmpty }.joined(separator: ". "))
            // It stands behind the card's edge
            .background(alignment: .topTrailing) { heron(56).offset(y: -52).padding(.trailing, isSmall ? 8 : 12) }
        // iOS takes a second thing to tap only in the larger one
        if !isSmall, let open = URL.inApp(its.open) { Link(destination: open) { whole } } else { whole }
    }

    private func leaf(_ its: WaitsOn.Newest) -> some View {
        HStack(spacing: 0) {
            if !isSmall || picture == nil { words(its) }
            if let picture {
                Color.clear.frame(maxWidth: isSmall ? .infinity : 128)
                    .overlay { picture.resizable().widgetAccentedRenderingMode(.desaturated).scaledToFill() }.clipped()
            }
        }
        .frame(maxWidth: .infinity).frame(height: isSmall ? 86 : 94).clipShape(ContainerRelativeShape())
    }

    @ViewBuilder private func words(_ its: WaitsOn.Newest) -> some View {
        if isSmall {
            Text(its.words.isEmpty ? its.title : its.words).typed(.small).lineLimit(3)
                .padding(.vertical, 9).padding(.horizontal, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(its.title).typed(.small, .medium).lineLimit(1)
                Text(its.words).typed(.small).foregroundStyle(.ink2).lineLimit(2)
            }
            .padding(.vertical, 13).padding(.horizontal, 14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // What is see-through stays so in iOS's one colour, and a whole card would be a white sheet
    private var ground: Color { way == .one ? .white.opacity(0.16) : .raised }

    // ---------- nothing waits, or it isn't named ----------

    private var alone: some View {
        Text(shown.says).letters(.title, isSmall ? 22 : 28, line: isSmall ? 26 / 22 : 32 / 28, close: isSmall ? -0.01 : -0.02, grows: isSmall ? .title2 : .title)
            .frame(maxWidth: isSmall ? .infinity : 252, alignment: .leading).padding(.horizontal, 16).padding(.top, 15)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                if (shown.count ?? 0) > 0 { heron(isSmall ? 66 : 104).padding(.trailing, isSmall ? 14 : 24).padding(.bottom, isSmall ? 7 : 9) }
            }
    }

    private func heron(_ size: CGFloat) -> some View { LiveHeron(way == .sky ? .asks : way == .black ? .night : .one, size) }

    // ---------- behind it ----------

    /// The crest of a cloud where something waits, else the clear sky with its two
    static func sky(_ count: Int?, isSmall: Bool) -> LiveSky {
        if (count ?? 0) > 0 { return LiveSky(clouds: [isSmall ? .init(name: "crest", wide: 2.5, out: 0.9, top: 46) : .init(name: "crest", wide: 1.2, out: 0.04, top: 20)]) }
        return LiveSky(clouds: isSmall ? [.init(name: "far", wide: 1.9, out: 0.4, top: 40), .init(name: "near", wide: 1.9, out: 0.5, top: 62)]
            : [.init(name: "far", wide: 1.12, out: 0.06, top: 24), .init(name: "near", wide: 1.12, out: 0.06, top: 72)], isClear: count == 0)
    }
}
