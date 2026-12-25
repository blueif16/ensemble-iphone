import SwiftUI

/// The way to our privacy policy. The page is our own, so it opens without the question that every other link gets (`asksBeforeLeaving`).
struct PolicyLink: View {
    var small = false
    var body: some View { Opens(small: small).environment(\.openURL, OpenURLAction { _ in .systemAction }) }

    private struct Opens: View {
        let small: Bool
        @Environment(\.openURL) private var open
        var body: some View { Button(A.policy) { open(Service.policy) }.buttonStyle(LinkButton(small: small)).accessibilityAddTraits(.isLink) }
    }
}
