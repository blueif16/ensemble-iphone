import SwiftUI

/// The frame: the three places with the pages that were opened in each, the bar that goes between them with the pill over it, and the tray, which rises
/// over it all with a new chat, the workflows or the person's own page.
struct MainView: View {
    /// A pairing code that came in a link
    @Binding var code: String?
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var space
    @State private var edges = EdgeInsets()

    private var connects: Bool { code != nil || [.none, .again, .removed, .newer, .older].contains(phone.account.state) }

    /// It was disconnected, here or on the computer
    private var left: Bool { [.none, .removed].contains(phone.account.state) }

    /// It has just been connected, and nobody has said yet whether it may ring
    private var asksToRing: Bool { phone.keep.tip != nil }

    var body: some View {
        ZStack {
            if connects { ConnectScreen(code: $code).transition(.opacity) } else if asksToRing { BellScreen().transition(.opacity) } else { places.transition(.opacity) }
        }
        .animation(.settle, value: [connects, asksToRing])
        .onChange(of: left) { if left { ways.forget() } }
        // The keyboard is none of the phone's own edges
        .background { Color.clear.onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets.even } action: { if $0.bottom < 100 { edges = $0 } } }
        .environment(\.edges, edges)
    }

    private var places: some View {
        let wide = width == .regular && height != .compact
        return HStack(spacing: 0) {
            if wide { PlacesColumn() }
            tabs.overlay(alignment: .bottom) {
                if !wide, ways.atRoot {
                    // It stands lower than the phone's own edge would have it, as far from the screen's as from its sides
                    PlacesBar().padding(.bottom, -edges.bottom).transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .ignoresSafeArea(.keyboard, edges: ways.atRoot ? .bottom : [])
        }
        .background(.paper)
        .animation(.settle, value: ways.atRoot)
        .environment(\.wide, wide).environment(\.growth, space)
        .sheet(isPresented: Binding { ways.tray != nil } set: { if !$0 { ways.tray = nil } }) { Tray() }
        .falling()
    }

    // Each place keeps what was opened in it, how far it was scrolled, and only the one in front is drawn
    private var tabs: some View {
        @Bindable var ways = ways
        return TabView(selection: $ways.place) {
            ForEach(Place.allCases, id: \.self) { place in
                Tab(value: place) {
                    NavigationStack(path: Binding { ways.paths[place] ?? [] } set: { ways.paths[place] = $0 }) {
                        PageOf(way: Ways.root(place)).wayBack(called: place.words).navigationDestination(for: Way.self) { PageOf(way: $0).grown($0, in: ways.grown.contains($0) ? space : nil) }
                    }
                    .withoutTabs()
                }
            }
        }
    }
}

/// What is only visited: it rises over the page, one closes it by drawing it down, and in it pages open as anywhere else
struct Tray: View {
    @Environment(Ways.self) private var ways
    /// What was in it, to be seen while it goes down
    @State private var was: [Way] = []

    var body: some View {
        let all = ways.tray ?? was
        ZStack {
            if let first = all.first {
                NavigationStack(path: Binding { Array(all.dropFirst()) } set: { if ways.tray != nil { ways.tray = [first] + $0 } }) {
                    PageOf(way: first).closes { ways.tray = nil }.navigationDestination(for: Way.self) { PageOf(way: $0) }
                }
            }
        }
        .onChange(of: ways.tray, initial: true) { if let now = ways.tray { was = now } }
        .presentationDragIndicator(.hidden).presentationBackground(.paper).presentationCornerRadius(Radius.card)
        .asksBeforeLeaving()
    }
}

extension Ways {
    /// The computer that the page in front is about, when it is about one
    func about(_ phone: Phone) -> Computer? {
        switch here {
        case .project(let id, _), .workflow(let id), .chat(let id), .step(let id, _), .review(let id): phone.whose(id)
        case .new, .run: begins
        default: nil
        }
    }
}

/// The page at an address. Another address is another page: where one takes the place of another of its kind, as a link and a notification do it, SwiftUI would go on
/// with what that one kept, its draft, its words and what its buttons answer, under the new name.
struct PageOf: View {
    let way: Way
    #if DEBUG
    @Environment(Ways.self) private var ways
    var body: some View { page.onAppear { ways.drawn.insert(way) }.onDisappear { ways.drawn.remove(way) }.id(way) }
    #else
    var body: some View { page.id(way) }
    #endif

    @ViewBuilder private var page: some View {
        switch way {
        case .inbox: InboxScreen()
        case .chats: ChatsScreen()
        case .projects: ProjectsScreen()
        case .workflows: WorkflowsScreen()
        case .project(let id, let files): ProjectScreen(id: id, at: files)
        case .workflow(let id): WorkflowScreen(id: id)
        case .run(let id): NewChatScreen(run: id)
        case .new(let project): NewChatScreen(project: project)
        case .chat(let id): ChatScreen(id: id)
        case .step(let chat, let step): StepScreen(chat: chat, step: step)
        case .review(let id): ReviewScreen(id: id)
        case .computer: ComputersScreen()
        case .account: AccountScreen()
        case .join: AddDeviceScreen()
        }
    }
}
