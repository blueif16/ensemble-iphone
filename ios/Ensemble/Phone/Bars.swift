import SwiftUI

extension View {
    /// The bar over a page that was opened from another: its name in the serif, in the middle, and at the right a round button (`RoundButton`). On the
    /// iPhone it is the system's, with its own way back; the Mac's pictures draw the same. `shown: false`: the page says its name itself, so that the bar
    /// doesn't, and only the way back to it is called by it.
    func topBar(_ title: String, sub: String? = nil, shown: Bool = true) -> some View {
        topBar(title, shown: shown) { if let sub { Text(sub) } } right: {}
    }
    func topBar(_ title: String, sub: String? = nil, @ViewBuilder right: @escaping () -> some View) -> some View {
        topBar(title, under: { if let sub { Text(sub) } }, right: right)
    }
    func topBar(_ title: String, shown: Bool = true, @ViewBuilder under: @escaping () -> some View, @ViewBuilder right: @escaping () -> some View) -> some View {
        modifier(TopBar(title: title, shown: shown, under: under, right: right))
    }

    /// The system's own row of tabs is put away: ours floats over the pages (Places.swift)
    func withoutTabs() -> some View {
        #if os(iOS)
        toolbarVisibility(.hidden, for: .tabBar)
        #else
        self
        #endif
    }
    /// The first page of the tray is closed where the others have their way back
    func closes(_ act: (() -> Void)?) -> some View {
        #if os(iOS)
        toolbar { if let act { ToolbarItem(placement: .topBarLeading) { RoundButton(.close, W.close, act: act) } } }
        #else
        self
        #endif
    }
    /// On what is dark by itself the clock couldn't be read
    func withoutClock() -> some View {
        #if os(iOS)
        statusBarHidden()
        #else
        self
        #endif
    }
    /// A place has its title in the page itself, and no bar over it
    func withoutBar() -> some View {
        #if os(iOS)
        toolbarVisibility(.hidden, for: .navigationBar)
        #else
        self
        #endif
    }
    /// What the way back to a page without a bar is called, to VoiceOver and in the list that a long press on it opens
    func wayBack(called name: String) -> some View {
        #if os(iOS)
        navigationTitle(name).navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

struct TopBar<Under: View, Right: View>: ViewModifier {
    let title: String
    let shown: Bool
    @ViewBuilder let under: () -> Under
    @ViewBuilder let right: () -> Right

    #if os(iOS)
    func body(content: Content) -> some View {
        content
            .goesUnder().navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if shown { ToolbarItem(placement: .principal) { words(.center) } }
                ToolbarItemGroup(placement: .topBarTrailing) { right() }
            }
            .toolbar(removing: shown ? nil : .title)
    }
    #else
    func body(content: Content) -> some View {
        content.goesUnder().safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: Space.beside) {
                RoundButton(.back, W.back) {}.floats(in: .circle)
                if shown { words(.center).frame(maxWidth: .infinity) } else { Spacer(minLength: 0) }
                HStack(spacing: Space.card) { right() }.frame(minWidth: Size.touch)
            }
            .padding(.horizontal, Space.float).padding(.bottom, Space.beside)
        }
    }
    #endif

    private func words(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(title).type(.head).foregroundStyle(.ink)
            HStack(spacing: 6) { under() }.type(.small).foregroundStyle(.ink3)
        }
        .lineLimit(1).barLetters().accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}
