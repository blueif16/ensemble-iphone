import SwiftUI

@main
struct EnsembleApp: App {
    @DelegateAdaptor(Delegate.self) private var delegate
    /// What the app keeps on this phone
    private static let folder = URL.applicationSupportDirectory.appending(path: "Ensemble")
    @State private var phone: Phone
    @State private var signedIn: SignedIn
    @State private var ways = Ways()
    @State private var code: String?
    /// What this phone keeps has been read: before that nothing is known, not even whether it is connected
    @State private var known = false
    @Environment(\.scenePhase) private var phase

    init() {
        #if DEBUG
        let phone = Sampled.phone ?? Phone(folder: Self.folder), signedIn = Sampled.signedIn ?? SignedIn(folder: Self.folder.appending(path: "account"))
        #else
        let phone = Phone(folder: Self.folder), signedIn = SignedIn(folder: Self.folder.appending(path: "account"))
        #endif
        _phone = State(initialValue: phone)
        signedIn.phone = phone
        _signedIn = State(initialValue: signedIn)
        // For an answer on a notification iOS starts the app behind the others, without any page
        AppleNotices.shared.pressed = { its, done in
            inTheBackground {
                await phone.notify.answer(its)
                Later.asks(phone)
                done()
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.paper.ignoresSafeArea()
                if known { pages }
            }
            .animation(.ease, value: known).animation(.settle, value: ways.example != nil)
            .environment(phone).environment(signedIn).environment(ways)
            .onOpenURL(perform: came)
            #if DEBUG
            .task { await Sampled.follows(ways) }
            #endif
            .onAppear {
                #if DEBUG
                Sampled.begins()
                #endif
                if ways.example == nil { Phone.clearExamples() } // the app was closed in the middle of one
                phone.notify.goes = { [ways] in ways.open($0) }
            }
            // "New chat" in Control Center: a phone that is connected goes to it, and one that may only look says there that it can't
            .onChange(of: known) {
                NewChatPress.shared.goes = { [phone, ways] in
                    guard phone.account.known != nil else { return }
                    ways.speaks = phone.account.may
                    ways.open(.new())
                }
            }
        }
        // The connection lives only while the app is in front, as the page's does while it is seen: what waits rings by itself (Notify)
        .onChange(of: phase, initial: true) {
            switch phase {
            case .active:
                signedIn.wake()
                Task {
                    await phone.wake()
                    known = true
                }
            case .background:
                inTheBackground {
                    await phone.sleep()
                    Later.asks(phone)
                }
            default: break
            }
        }
        .goesLater(phone)
    }

    @ViewBuilder private var pages: some View {
        if let example = ways.example { LookingAround(phone: example) { ways.example = nil }.transition(.opacity) } else { MainView(code: $code).asksBeforeLeaving() }
    }

    // A page's address, or a computer's code
    private func came(_ url: URL) {
        ways.example = nil
        if let way = Way(url.absoluteString) { ways.open(way) } else if phone.readCode(url.absoluteString) != nil { code = url.absoluteString }
    }
}
