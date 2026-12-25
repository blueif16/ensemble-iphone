import SwiftUI

/// The person's account: who, what our cloud has and how long it stays, their devices, and the ways out of it. The website's page has the same
/// (cloud/account/page.js); there one can only sign out.
struct AccountScreen: View {
    @Environment(SignedIn.self) private var signedIn
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.dismiss) private var dismiss
    @State private var deletes = false

    var body: some View {
        Paper {
            VStack(alignment: .leading, spacing: 0) {
                if let person = signedIn.person {
                    PersonHead(person: person)
                    if let has = signedIn.has {
                        if let why = signedIn.isAway, let heard = signedIn.heard { Away(words: A.itWas(why, heard)).padding(.top, 12) }
                        CloudPart(has: has)
                        DevicesPart(has: has)
                    } else if let why = signedIn.isAway {
                        PartHead(A.cantShow)
                        Away(words: A.cantShowBody(why))
                    } else {
                        Text(W.oneMoment).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.top, 28)
                    }
                    WaysOut(deletes: $deletes)
                } else {
                    Nobody()
                }
            }
            .padding(.top, Space.edge).padding(.bottom, 48)
        }
        .topBar(A.account, shown: false)
        .navigationDestination(isPresented: $deletes) { DeleteAccount(connected: phone.account.known != nil) }
        .task { await signedIn.look() }
        .onChange(of: deletes) { if !deletes { signedIn.forgetsStays() } }
        .onChange(of: signedIn.person == nil) { if signedIn.person == nil { leave() } }
    }

    // Signed out or deleted: what is under it says so. In the tray the page for deleting, which may lie over this one, goes with it
    private func leave() {
        if let tray = ways.tray, tray.contains(.account) { ways.tray = Array(tray.prefix { $0 != .account }) } else { dismiss() }
    }
}

private struct PersonHead: View {
    let person: Person

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PersonFace(size: 88).padding(.bottom, Space.inside)
            Heading(person.name).asTitle()
            VStack(alignment: .leading, spacing: 0) {
                PersonAddress(person: person, kind: .body)
                if let with = A.withWhom(person) { Text(with).type(.body).foregroundStyle(.ink2) }
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, Space.edge)
    }
}

/// Why the page isn't as it is now, or not there at all
private struct Away: View {
    let words: String
    @Environment(SignedIn.self) private var signedIn

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(words).type(.body).foregroundStyle(.ink2).announced(words)
            Button(W.tryAgain) { Task { await signedIn.look() } }.buttonStyle(LinkButton())
        }
        .padding(.horizontal, Space.edge)
    }
}

/// The devices and how each stands. A press on one says what our cloud has from it.
private struct DevicesPart: View {
    let has: Has
    @Environment(SignedIn.self) private var signedIn
    @State private var opened: Has.Device?

    var body: some View {
        let onePhone = has.devices.count(where: \.isPhone) == 1
        VStack(alignment: .leading, spacing: 0) {
            PartHead(A.yourDevices)
            if has.computers.isEmpty {
                ItemRow(A.firstComputer, value: A.notThere)
                ShareLink(item: signedIn.service.download) { ItemRow(A.sendPage, icon: .share) }.buttonStyle(RowButton())
            }
            ForEach(has.devices) { device in
                Button { opened = device } label: {
                    if device.isPhone, onePhone { ItemRow(device.name, about: A.phoneKeeps) } else { ItemRow(device.name, value: A.stands(device), in: device.online ? .done : .ink2) }
                }
                .buttonStyle(RowButton())
            }
        }
        .sheet(item: $opened) { DeviceSheet(device: $0, has: has) }
    }
}

/// Somebody came here by a link while nobody is signed in
private struct Nobody: View {
    @Environment(SignedIn.self) private var signedIn

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if signedIn.logins?.isEmpty == true {
                Heading(A.notOpen)
                Text(A.notOpenBody).type(.body).foregroundStyle(.ink2).padding(.top, 12)
            } else {
                Heading(A.signIn)
                Text(A.signInFor).type(.body).foregroundStyle(.ink2).padding(.top, 12)
                VStack(spacing: 0) {
                    if let why = signedIn.cantAsk, signedIn.logins == nil { Happened(A.cantSignIn(why)) { Task { await signedIn.looksForLogins(again: true) } } } else { Logins() }
                }
                .padding(.vertical, 24)
                if let logins = signedIn.logins { Text(A.weGet(logins)).type(.small).foregroundStyle(.ink2) }
            }
        }
        .padding(.horizontal, Space.edge)
        .task { await signedIn.looksForLogins() }
    }
}

/// Signing out, and deleting, which has a page of its own
private struct WaysOut: View {
    @Binding var deletes: Bool
    @Environment(SignedIn.self) private var signedIn
    @Environment(Phone.self) private var phone
    @State private var asks = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let stays = signedIn.stays, !deletes { Happened(stays) { signOut(disconnects: false) }.padding(.horizontal, Space.edge).padding(.bottom, Space.card) }
            Button { asks = true } label: { ItemRow(A.signOut, busy: signedIn.leaving == .signsOut) }.buttonStyle(RowButton())
            Button {
                signedIn.forgetsStays()
                deletes = true
            } label: { ItemRow(A.delete, danger: true) }.buttonStyle(RowButton())
        }
        .disabled(signedIn.leaving != nil).padding(.top, 20)
        .animation(.ease, value: signedIn.stays)
        .sheet(isPresented: $asks) { SignOutSheet(connected: phone.account.known != nil, signsOut: signOut) }
    }

    // Disconnecting doesn't wait for signing out, which our service has to answer. Without that the person is still signed in, and this page says why
    private func signOut(disconnects: Bool) {
        if disconnects { Task { await phone.disconnect() } }
        Task { await signedIn.signOut() }
    }
}

private struct SignOutSheet: View {
    /// This phone is, to computers
    let connected: Bool
    let signsOut: (_ disconnects: Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage("\(A.signOut)?", fits: true) {
            Text(connected ? A.signOutBody : A.signOutBodyAlone).type(.body).foregroundStyle(.ink).padding(.horizontal, Space.edge)
            Ends {
                Button(A.signOut) { go(false) }.buttonStyle(TintedButton(wide: true))
                if connected { Button(A.signOutToo) { go(true) }.buttonStyle(TintedButton(wide: true, danger: true)) }
            }
        }
    }

    private func go(_ disconnects: Bool) {
        dismiss()
        signsOut(disconnects)
    }
}
