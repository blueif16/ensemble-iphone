import SwiftUI

/// What a sheet has in it: what it is about, in the serif, and whatever belongs to it, which scrolls when there is more of it than room. For
/// `.sheet { SheetPage(title) { … } }`. Words in it keep `Space.edge` from its sides, rows go from side to side, and buttons stand in `Ends`. One
/// closes it by drawing it down. `fits`: as high as what is in it, for a few words and buttons.
struct SheetPage<Content: View>: View {
    let title: String
    var fits = false
    @ViewBuilder let content: Content
    @State private var height: CGFloat = 0
    @State private var place = ScrollPosition()
    @Environment(\.dismiss) private var dismiss

    init(_ title: String, fits: Bool = false, @ViewBuilder content: () -> Content) { (self.title, self.fits, self.content) = (title, fits, content()) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Heading(title, .title).padding(.horizontal, Space.edge).padding(.top, 32).padding(.bottom, 12)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, Space.float)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize).scrollPosition($place)
        // The keyboard comes before iOS has lifted the sheet over it, and what was scrolled up until then stays so, though now all of it has room
        .onScrollGeometryChange(for: Bool.self) { at in
            at.contentSize.height + at.contentInsets.top + at.contentInsets.bottom <= at.containerSize.height + 1 && at.contentOffset.y + at.contentInsets.top > 1
        } action: { if $1 { place.scrollTo(edge: .top) } }
        .presentationDetents(fits ? [.height(max(height, 1))] : [.medium, .large])
        .presentationDragIndicator(.visible).presentationBackground(.paper).presentationCornerRadius(Radius.card)
        .givesWayToOther { dismiss() }
    }
}

/// The buttons at a sheet's or a page's end, under each other and as wide as it: `Ends { Button(…); Button(…) }`. A sheet comes up under the finger that opened
/// it, so they answer once they could be read.
struct Ends<Buttons: View>: View {
    @ViewBuilder let buttons: Buttons
    var body: some View { VStack(spacing: Space.card) { buttons }.onceRead().padding(.horizontal, Space.edge).padding(.top, 24) }
}

extension View {
    /// Whatever lies over a page closes when something is opened from outside, by a notification or a link. The page stays as it was left, in its place, so
    /// what it has opened would stay too, over the new page.
    func givesWayToOther(_ close: @escaping () -> Void) -> some View { modifier(GivesWay(close: close)) }

    /// Where a link goes, before it is opened: every link in the pages under this asks first. What an agent writes names its links as it likes.
    func asksBeforeLeaving() -> some View { modifier(Leaving()) }
}

private struct GivesWay: ViewModifier {
    let close: () -> Void
    @Environment(Ways.self) private var ways
    func body(content: Content) -> some View { content.onChange(of: ways.opened) { close() } }
}

private struct Leaving: ViewModifier {
    @Environment(\.openURL) private var open
    @State private var to: Address?
    private struct Address: Identifiable { let url: URL; var id: String { url.absoluteString } }

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                guard ["http", "https"].contains(url.scheme?.lowercased()) else { return .discarded }
                to = Address(url: url)
                return .handled
            })
            .sheet(item: $to) { LeavingSheet(url: $0.url, open: open) }
    }
}

struct LeavingSheet: View {
    let url: URL
    let open: OpenURLAction
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        SheetPage(W.linkTitle, fits: true) {
            address.type(.body).textSelection(.enabled).padding(.horizontal, Space.edge)
            Ends {
                Button(W.open) { open(url); dismiss() }.buttonStyle(MainButton(wide: true))
                Button(copied ? W.copied : W.copyLink) { copy(url.absoluteString); copied = true }.buttonStyle(TintedButton(wide: true))
            }
            .sensoryFeedback(.success, trigger: copied)
        }
    }

    // The site stands out, the rest of the address is there to read
    private var address: Text {
        let all = url.absoluteString
        guard let host = url.host(percentEncoded: true), let at = all.range(of: host) else { return Text(all).foregroundStyle(.ink2) }
        let port = url.port.map { ":\($0)" } ?? ""
        let rest = String(all[at.upperBound...].dropFirst(port.count))
        let before = Text(String(all[..<at.lowerBound])).foregroundStyle(.ink2), after = Text(rest == "/" ? "" : rest).foregroundStyle(.ink2)
        return Text("\(before)\(Text(host + port).font(.of(.strong)).foregroundStyle(.ink))\(after)")
    }
}
