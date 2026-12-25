import SwiftUI

extension View {
    /// What stays at a page's foot while the page goes under it, into the paper: `ScrollView { … }.foot { Buttons() }`. It is as low as the places are, and
    /// close over the keyboard while there is one, so what is in it keeps nothing free under itself. Over it stands that the page's computer can't be
    /// reached, when it lasts; `away: false` where the page's own pill says so.
    func foot(away: Bool = true, @ViewBuilder _ bar: () -> some View) -> some View {
        let all = Foot(away: away, bar: bar())
        return safeAreaInset(edge: .bottom, spacing: 0) {
            all.background {
                // Closed before the first words in it begin, however high it is. The system's own edge only blurs, and large letters are read through that
                VStack(spacing: 0) {
                    LinearGradient(colors: [.paper.opacity(0), .paper], startPoint: .top, endPoint: .bottom).frame(height: 28)
                    Color.paper
                }
                .padding(.top, -Space.float).ignoresSafeArea()
            }
        }
    }

    /// The same at a page's top, under the clock and the bar with its name: paper, once the page has gone `after` so many points
    func goesUnder(after: CGFloat = 4) -> some View { modifier(GoesUnder(after: after)) }
}

private struct GoesUnder: ViewModifier {
    let after: CGFloat
    @State private var under = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { [after] in $0.contentOffset.y + $0.contentInsets.top > after } action: { under = $1 }
            .overlay {
                GeometryReader { room in
                    let top = room.safeAreaInsets.top, high = top + 20
                    LinearGradient(stops: [.init(color: .paper, location: max(0, top - 6) / high), .init(color: .paper.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: high).offset(y: -top)
                }
                .opacity(under ? 1 : 0).animation(.ease, value: under).allowsHitTesting(false)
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
        let under = under ?? edges, writes = under.hasKeyboard(over: edges)
        VStack(spacing: Space.card) {
            if away { AwayPill().frame(maxWidth: Size.column).padding(.horizontal, Space.float) }
            bar
        }
        .padding(.bottom, writes ? 10 : wide ? Space.float : PlacesBar.floor(under) - under.bottom)
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets.even } action: { self.under = $0 }
        .animation(.ease, value: writes)
    }
}
