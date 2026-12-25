import SwiftUI

extension View {
    /// What stays at a page's foot while the page goes under it, which gets softer there: `ScrollView { … }.foot { Buttons() }`. It is as low as the places
    /// are, and close over the keyboard while there is one, so what is in it keeps nothing free under itself. Over it stands that the page's computer can't
    /// be reached, when it lasts; `away: false` where the page's own pill says so.
    @ViewBuilder func foot(away: Bool = true, @ViewBuilder _ bar: () -> some View) -> some View {
        let all = Foot(away: away, bar: bar())
        if #available(iOS 26, macOS 26, *) {
            safeAreaBar(edge: .bottom, spacing: 0) { all }.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            safeAreaInset(edge: .bottom, spacing: 0) {
                all.background { LinearGradient(colors: [.paper.opacity(0), .paper], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.55)).ignoresSafeArea() }
            }
        }
    }
}

private struct Foot<Bar: View>: View {
    let away: Bool
    let bar: Bar
    @Environment(\.edges) private var edges
    @Environment(\.wide) private var wide
    /// What is kept free under it: the phone's own edge, more of it while there is a keyboard, and nothing in an iPad's tray
    @State private var under: EdgeInsets?

    var body: some View {
        let under = under ?? edges, writes = under.bottom > edges.bottom
        VStack(spacing: Space.card) {
            if away { AwayPill().frame(maxWidth: Size.column).padding(.horizontal, Space.float) }
            bar
        }
        .padding(.bottom, writes ? 10 : wide ? Space.float : PlacesBar.floor(under) - under.bottom)
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { self.under = $0 }
        .animation(.ease, value: writes)
    }
}
