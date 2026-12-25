import SwiftUI

/// The person's picture in a circle, or the first letter of their name when they have none
struct PersonFace: View {
    var size: CGFloat = 64
    @Environment(SignedIn.self) private var signedIn

    var body: some View {
        ZStack {
            Circle().fill(.wash)
            if let face = signedIn.face {
                Image(decorative: face, scale: 1).resizable().scaledToFill().transition(.opacity)
            } else if signedIn.person?.picture == nil {
                Text(signedIn.person?.letter ?? "").font(.custom(Face.title.rawValue, fixedSize: size / 2)).foregroundStyle(.ink)
            }
        }
        .frame(width: size, height: size).clipShape(.circle)
        .accessibilityHidden(true)
    }
}

/// Their address, when it isn't their name already. A long one breaks at its signs.
struct PersonAddress: View {
    let person: Person
    let kind: Kind

    var body: some View {
        if !person.address.isEmpty, person.address != person.name {
            Text(person.address.replacing("@", with: "\u{200B}@").replacing(".", with: "\u{200B}.")).type(kind).foregroundStyle(.ink2).accessibilityLabel(person.address)
        }
    }
}
