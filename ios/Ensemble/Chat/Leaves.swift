import SwiftUI

/// Where a link in a text goes: one whose whole address can be read there opens at once. For any other the person is asked first, with the address
/// (`asksBeforeLeaving`): what stands behind a site's name can carry something out.
nonisolated enum Leaves {
    private static let mark = "asked:"
    static func asked(_ to: URL) -> URL { URL(string: mark + to.absoluteString) ?? to }
    /// The address again, when it is one of those
    static func from(_ link: URL) -> URL? { link.absoluteString.hasPrefix(mark) ? URL(string: String(link.absoluteString.dropFirst(mark.count))) : nil }
}

extension View {
    /// Around texts of an agent's, in a page as in a sheet: the question comes from here, since a page under a sheet can't ask
    func leaves() -> some View { modifier(OfTexts()).asksBeforeLeaving().environment(\.openURL, OpenURLAction { _ in .systemAction }) }
}

private struct OfTexts: ViewModifier {
    @Environment(\.openURL) private var ask
    func body(content: Content) -> some View {
        content.environment(\.openURL, OpenURLAction { link in
            guard let to = Leaves.from(link) else { return .systemAction }
            ask(to)
            return .handled
        })
    }
}
