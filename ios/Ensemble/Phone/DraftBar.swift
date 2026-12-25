import SwiftUI

extension View {
    /// The bar over a draft: what it is about, and the button that closes it, since a draft comes out of its picture and goes back into it. `dark`: it lies
    /// on the dark table. `opens`: a press on the name leads there. `full`: the way to the whole screen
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

    #if os(iOS)
    func body(content: Content) -> some View {
        content
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline).navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { closes }
                ToolbarItem(placement: .principal) { name }
                if let full { ToolbarItem(placement: .topBarTrailing) { WhiteButton(.full, W.full, act: full) } }
            }
            .toolbarBackground(ground, for: .navigationBar).toolbarBackgroundVisibility(dark ? .visible : .automatic, for: .navigationBar)
            .toolbarColorScheme(dark ? .dark : nil, for: .navigationBar)
            .accessibilityAction(.escape, close) // the system's own goes with its button
    }
    #else
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: Space.beside) {
                closes.background(under, in: .circle)
                name.frame(maxWidth: .infinity)
                ZStack { if let full { WhiteButton(.full, W.full, act: full).background(under, in: .circle) } }.frame(width: Size.touch)
            }
            .padding(.horizontal, Space.float).padding(.bottom, Space.beside).background(ground)
        }
    }
    private var under: Color { dark ? .onDark : .wash }
    #endif

    // The bar is dark by itself then, in the light too, and there the table has another colour: it gets the one that the page has
    private var ground: Color {
        var all = EnvironmentValues()
        all.colorScheme = scheme
        return dark ? Color(Paint.stage.resolve(in: all)) : .paper
    }

    @ViewBuilder private var closes: some View { if dark { WhiteButton(.close, W.close, act: close) } else { RoundButton(.close, W.close, act: close) } }

    @ViewBuilder private var name: some View {
        let words = Text(title).type(.head).foregroundStyle(dark ? Color.white : .ink).lineLimit(1).accessibilityAddTraits(.isHeader)
        if let opens { words.contentShape(.rect).onTapGesture(perform: opens).accessibilityAction(named: W.openChat, opens) } else { words }
    }
}
