import SwiftUI

extension View {
    /// The bar over a draft: what it is about, and the button that closes it, since a draft comes out of its picture and goes back into it. `dark`: under it
    /// is the dark table. `opens`: a press on the name leads there. `full`: the way to the whole screen
    func draftBar(_ title: String, dark: Bool, close: @escaping () -> Void, opens: (() -> Void)?, full: (() -> Void)?) -> some View {
        modifier(DraftBar(title: title, dark: dark, close: close, opens: opens, full: full))
    }
}

private struct DraftBar: ViewModifier {
    let title: String
    let dark: Bool
    let close: () -> Void
    let opens, full: (() -> Void)?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.wide) private var wide
    /// The clock has the colour that suits the bar, all along the screen. An iPad's stands over the column with the places too, so there the bar is paper
    private var night: Bool { dark && !wide }

    #if os(iOS)
    func body(content: Content) -> some View {
        content
            .goesUnder(after: dark ? .infinity : 4).navigationTitle(title).navigationBarTitleDisplayMode(.inline).navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { closes }
                ToolbarItem(placement: .principal) { name }
                if let full { ToolbarItem(placement: .topBarTrailing) { button(.full, W.full, act: full) } }
            }
            .toolbarBackground(ground, for: .navigationBar).toolbarBackgroundVisibility(dark ? .visible : .automatic, for: .navigationBar)
            .toolbarColorScheme(night ? .dark : nil, for: .navigationBar)
            .accessibilityAction(.escape, close) // the system's own goes with its button
    }
    #else
    func body(content: Content) -> some View {
        content.goesUnder(after: dark ? .infinity : 4).safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: Space.beside) {
                closes.background(under, in: .circle)
                name.frame(maxWidth: .infinity)
                ZStack { if let full { button(.full, W.full, act: full).background(under, in: .circle) } }.frame(width: Size.touch)
            }
            .padding(.horizontal, Space.float).padding(.bottom, Space.beside).background { if dark { ground.ignoresSafeArea() } }
        }
    }
    private var under: Color { night ? .onDark : .wash }
    #endif

    // The bar is dark by itself then, in the light too, and there the table has another colour: it gets the one that the page has
    private var ground: Color {
        var all = EnvironmentValues()
        all.colorScheme = scheme
        return night ? Color(Paint.stage.resolve(in: all)) : .paper
    }

    private var closes: some View { button(.close, W.close, act: close) }
    @ViewBuilder private func button(_ icon: AppIcon.Name, _ words: String, act: @escaping () -> Void) -> some View {
        if night { WhiteButton(icon, words, act: act) } else { RoundButton(icon, words, act: act) }
    }

    @ViewBuilder private var name: some View {
        let words = Text(title).type(.head).foregroundStyle(night ? Color.white : .ink).lineLimit(1).barLetters().accessibilityAddTraits(.isHeader)
        if let opens { words.contentShape(.rect).onTapGesture(perform: opens).accessibilityAction(named: W.openChat, opens) } else { words }
    }
}
