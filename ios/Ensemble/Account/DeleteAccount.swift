import AuthenticationServices
import SwiftUI

/// Deleting the account: what goes and what stays, and a button that names it. It takes this page and that button; nothing else in the app deletes it.
struct DeleteAccount: View {
    /// This phone is connected to computers
    let connected: Bool
    @Environment(SignedIn.self) private var signedIn
    @Environment(\.authorizationController) private var apple

    var body: some View {
        Paper {
            if let person = signedIn.person { DeleteAbout(its: Deleting(person, signedIn.has, computers: signedIn.has?.computers ?? signedIn.computers, connected: connected)) }
        }
        .foot(away: false) {
            VStack(spacing: Space.beside) {
                if let stays = signedIn.stays { Text(stays).type(.body).foregroundStyle(.fail).frame(maxWidth: .infinity, alignment: .leading).announced(stays) }
                Button { Task { await signedIn.delete(apple.newCode) } } label: {
                    HStack(spacing: 8) {
                        if signedIn.leaving == .deletes { ProgressView().controlSize(.small) }
                        Text(signedIn.leaving == .deletes ? A.deleting : A.delete)
                    }
                }
                .buttonStyle(TintedButton(wide: true, danger: true)).disabled(signedIn.leaving != nil)
            }
            .padding(.horizontal, Space.edge).asWideAsText()
        }
        .topBar(A.delete, shown: false)
        // Under way it can't be left: how it ended is said here
        .navigationBarBackButtonHidden(signedIn.leaving != nil).interactiveDismissDisabled(signedIn.leaving != nil)
        .animation(.ease, value: signedIn.stays)
        .sensoryFeedback(.error, trigger: signedIn.stays) { $1 != nil }
        // What there is may be older than a day, and what it says here has to be true
        .task { await signedIn.look() }
    }
}

private struct DeleteAbout: View {
    let its: Deleting

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Heading(A.deleteTitle)
                Text(A.deleteLead).type(.body).foregroundStyle(.ink2)
                ForEach(its.warnings, id: \.self) { Text($0).type(.strong).foregroundStyle(.ink) }
            }
            .padding(.horizontal, Space.edge)
            parts(A.goes, its.goes)
            parts(A.stays, its.stays)
        }
        .padding(.top, Space.edge).padding(.bottom, 24)
    }

    @ViewBuilder private func parts(_ title: String, _ all: [Deleting.Part]) -> some View {
        if !all.isEmpty {
            PartHead(title)
            ForEach(all) { ItemRow($0.name, about: $0.words) }
        }
    }
}
