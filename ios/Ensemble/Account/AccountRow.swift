import SwiftUI

/// On top of the person's page: who is signed in, which opens the account, or the way to sign in. Nothing while the service has no sign-in open.
struct AccountRow: View {
    @Environment(SignedIn.self) private var signedIn
    @Environment(Ways.self) private var ways
    @State private var signsIn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let person = signedIn.person {
                Button { ways.go(.account) } label: { WhoRow(person: person) }.buttonStyle(RowButton()).accessibilityHint(A.account)
            } else {
                if let news = signedIn.news {
                    Happened(A.says(news, connected: true)).padding(.horizontal, Space.edge).padding(.bottom, Space.card).onDisappear(perform: signedIn.hasSaid)
                }
                if signedIn.logins?.isEmpty == false {
                    Button { signsIn = true } label: { ItemRow(A.signIn, about: A.signInFor, icon: .right) }.buttonStyle(RowButton())
                }
            }
        }
        .animation(.ease, value: signedIn.person != nil)
        .task { await signedIn.looksForLogins() }
        .sheet(isPresented: $signsIn, onDismiss: signedIn.forgetsFailure) { SignInSheet() }
    }
}

private struct WhoRow: View {
    let person: Person
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        let large = text.isAccessibilitySize
        let beside = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: Space.inside))
        HStack(spacing: Space.inside) {
            beside {
                PersonFace()
                VStack(alignment: .leading, spacing: 0) {
                    Text(person.name).type(.title).asTitle().foregroundStyle(.ink)
                    PersonAddress(person: person, kind: .small)
                }
                .lineLimit(large ? nil : 2).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            FixedIcon(.right).foregroundStyle(.ink)
        }
        .padding(.horizontal, Space.edge).padding(.top, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The logins for somebody whose phone is connected already
struct SignInSheet: View {
    @Environment(SignedIn.self) private var signedIn
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(A.signIn, fits: true) {
            VStack(alignment: .leading, spacing: 0) {
                Text(A.signInFor).type(.body).foregroundStyle(.ink2)
                Logins().padding(.vertical, 24)
                Text(A.weGet(signedIn.logins ?? [])).type(.small).foregroundStyle(.ink2)
            }
            .padding(.horizontal, Space.edge)
        }
        .onChange(of: signedIn.person != nil) { if signedIn.person != nil { dismiss() } }
    }
}
