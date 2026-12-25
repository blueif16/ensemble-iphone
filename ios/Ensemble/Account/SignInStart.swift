import SwiftUI

/// The first start, while this phone is connected to no computer: under the whole sky what the app is for, the logins, and the way on without an account.
/// Whoever is signed in is told which computers they have, or how they get the first. `without`: goes on to the page for the number. `number`: the field
/// for it, where to find it, and the camera.
struct SignInStart<Number: View>: View {
    let without: () -> Void
    @ViewBuilder let number: Number
    @Environment(SignedIn.self) private var signedIn

    var body: some View {
        let shows = signedIn.startPage(without: false)
        ZStack {
            switch shows {
            case .nothing, .logins:
                Welcome {
                    VStack(spacing: 0) {
                        if shows == .logins { WaysIn(without: without) }
                        StartLinks()
                    }
                }
                .transition(.opacity)
            case .number: StartLeaf(title: W.numberTitle) { number }.transition(.opacity)
            case .person: PersonStart { number }.transition(.opacity)
            }
        }
        .animation(.settle, value: shows)
        .modifier(AsksForPerson())
    }
}

/// What the pages of the start ask the service: which logins there are, and, of somebody who comes back from putting Ensemble on the computer, whether it is there
private struct AsksForPerson: ViewModifier {
    @Environment(SignedIn.self) private var signedIn
    @Environment(Phone.self) private var phone
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .task { await signedIn.looksForLogins() }
            .onChange(of: phone.isOffline) { if !phone.isOffline { Task { await signedIn.looksForLogins() } } }
            .onChange(of: phase) { if phase == .active, signedIn.person != nil { Task { await signedIn.look() } } }
    }
}

/// The app's mark and what it is for, two herons on their way, and whatever there is to press. When the letters are large it scrolls.
private struct Welcome<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.edges) private var edges
    @ScaledMetric(relativeTo: .body) private var lead = 320.0

    var body: some View {
        ViewThatFits(in: .vertical) {
            all
            ScrollView { all }.scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Sky(.start).ignoresSafeArea() }
    }

    private var all: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Its box is a little wider than what is drawn in it, which stands over the letters' edge here
            AppMark().padding(.leading, -4).padding(.bottom, 20)
            // As high as their words are: beside the room that is left here they would be cut off
            Heading(A.meet).fixedSize(horizontal: false, vertical: true)
            Text(A.what).type(.body).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: lead, alignment: .leading).padding(.top, Space.float)
            GeometryReader { room in
                if room.size.height >= 130 {
                    Heron(.first).scaleEffect(120 / 128, anchor: .topLeading).offset(x: room.size.width * 0.46, y: room.size.height * 0.06)
                    Heron(.third).scaleEffect(64 / 66, anchor: .topLeading).offset(x: room.size.width * 0.1, y: room.size.height * 0.46)
                }
            }
            content.fixedSize(horizontal: false, vertical: true).padding(.top, 24)
        }
        .padding(.top, 24).padding(.horizontal, Space.edge).padding(.bottom, max(0, PlacesBar.floor(edges) - edges.bottom))
        .frame(maxWidth: Size.column, alignment: .leading).frame(maxWidth: .infinity)
    }
}

/// Nobody is signed in: the logins, and as plain to see the way without one
private struct WaysIn: View {
    let without: () -> Void
    @Environment(SignedIn.self) private var signedIn

    var body: some View {
        VStack(spacing: Space.card) {
            if let news = signedIn.news { Happened(A.says(news, connected: false), raised: true).onDisappear(perform: signedIn.hasSaid) }
            if let why = signedIn.cantAsk, signedIn.logins == nil {
                Happened(A.cantSignIn(why), raised: true) { Task { await signedIn.looksForLogins(again: true) } }
            } else { Logins(raised: true) }
            Button(action: without) { Text(A.without) }.buttonStyle(LoginButton(raised: true))
                .opacity(signedIn.trying == nil ? 1 : 0.45).allowsHitTesting(signedIn.trying == nil)
        }
        .frame(maxWidth: Logins.width)
    }
}

/// Under whatever else there is to press, as long as nothing is connected: the app with an example in it, and our privacy policy
struct StartLinks: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                ExampleLink()
                Spacer(minLength: Space.float)
                PolicyLink(small: true)
            }
            VStack(alignment: .leading, spacing: 0) {
                ExampleLink()
                PolicyLink(small: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: Logins.width)
    }
}

/// Somebody is: the computers they have, or how they get their first. Their account stays one press away.
private struct PersonStart<Number: View>: View {
    @ViewBuilder let number: Number
    @Environment(SignedIn.self) private var signedIn
    @State private var opens = false

    var body: some View {
        let names = signedIn.computers.map(\.name)
        Group {
            if names.isEmpty {
                StartLeaf(before: A.youAreIn, in: .done, title: A.putItThere, lead: A.runsOn) {
                    ShareLink(item: signedIn.service.download) { Named(A.sendPage, .share) }.buttonStyle(MainButton(wide: true)).padding(.top, 24)
                    Heading(A.isThere, .head).padding(.top, 48)
                    Text(W.numberLead).type(.body).foregroundStyle(.ink2)
                    number
                }
            } else {
                StartLeaf(before: signedIn.person.map { A.hello($0, names) } ?? A.already(names), title: names.count > 1 ? A.oneShows : W.numberTitle) { number }
            }
        }
        .overlay(alignment: .topTrailing) {
            RoundButton(.person, A.account) { opens = true }.floats(in: .circle, answers: true).padding(.trailing, Space.edge).padding(.top, 8)
        }
        .sheet(isPresented: $opens) {
            NavigationStack { PageOf(way: .account).closes { opens = false } }
                .presentationDragIndicator(.hidden).presentationBackground(.paper).presentationCornerRadius(Radius.card)
        }
    }
}

/// A page of the start on paper: what is so far, what the page is about, and what there is to do. `barred`: it was opened from another and has the
/// system's bar over it.
struct StartLeaf<Content: View>: View {
    private let before: String?
    private let colour: Color
    private let title: String
    private let lead: String?
    private let barred: Bool
    private let content: Content

    init(before: String? = nil, in colour: Color = .ink2, title: String, lead: String? = nil, barred: Bool = false, @ViewBuilder content: () -> Content) {
        (self.before, self.colour, self.title, self.lead, self.barred, self.content) = (before, colour, title, lead, barred, content())
    }

    var body: some View {
        Paper {
            VStack(alignment: .leading, spacing: 0) {
                if let before { Text(before).type(.body).foregroundStyle(colour).padding(.bottom, 12) }
                // The page that has a bar is the one with a keyboard, and what is under its field needs the room
                Heading(title, barred ? .title : .screen)
                if let lead { Text(lead).type(.body).foregroundStyle(.ink2).padding(.top, 12) }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // The words begin at the same height on both: the bar is 54 high
            .padding(.horizontal, Space.edge).padding(.top, barred ? 30 : 84).padding(.bottom, 24)
        }
    }
}
