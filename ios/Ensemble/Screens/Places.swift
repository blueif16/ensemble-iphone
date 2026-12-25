import SwiftUI

/// The three places at the bottom and New beside them, floating over the page, and over them the pill that says what goes on. While one reads on, the
/// places draw back to the one that is open and the pill comes down between them. Like a phone's own bar it doesn't grow with the text.
struct PlacesBar: View {
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.edges) private var edges
    @Environment(\.dynamicTypeSize) private var text
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var space

    /// How far over the screen's edge it stands
    static func floor(_ edges: EdgeInsets) -> CGFloat { max(16, edges.bottom - 12) }
    /// From the screen's edge to the pill
    private static func pill(_ edges: EdgeInsets) -> CGFloat { floor(edges) + Size.places + Space.card }
    /// What a place leaves free at its end, `under` a pill as high as it is, or without one
    static func room(under pill: CGFloat, _ edges: EdgeInsets) -> CGFloat { Self.pill(edges) + (pill > 0 ? pill + 40 : 38) }

    var body: some View {
        let mini = ways.dock.mini, says = NowPill.says(phone, in: ways.place)
        let between = mini && phone.lockScreen.offer == nil && !text.isAccessibilitySize // the card and large letters need more room than there is between the two
        Floating {
            ZStack(alignment: .bottom) {
                NowPill().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { ways.dock.over = $0 }
                    .padding(.horizontal, between ? 70 : 0).padding(.bottom, between ? 2 : Size.places + Space.card)
                HStack(spacing: Space.card) {
                    tabs(mini)
                    if mini { Spacer(minLength: 0) }
                    Button { ways.go(.new()) } label: { FixedIcon(.pen).foregroundStyle(.ink).frame(width: Size.places, height: Size.places).contentShape(.circle) }
                        .buttonStyle(.plain).floats(in: .circle, answers: true).accessibilityLabel(W.newChat)
                }
            }
        }
        .frame(maxWidth: 430).padding(.horizontal, Space.float).padding(.bottom, Self.floor(edges))
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) { if !isOverSky { paper(mini, over: says && !between) } }
        .animation(still ? nil : .settle, value: mini).animation(still ? nil : .settle, value: says)
        .sensoryFeedback(.selection, trigger: ways.place)
        .accessibilityElement(children: .contain)
    }

    /// Nothing waits, and the open sky is behind it
    private var isOverSky: Bool { ways.place == .inbox && phone.waits == 0 && phone.known.contains(.inbox) }

    // The page goes into the paper under it, and is gone where the pill ends: between that and the places nothing of a row is left. Large letters are gone
    // where it begins, since through its glass they couldn't be told from its own
    private func paper(_ mini: Bool, over: Bool) -> some View {
        let pill = Self.pill(edges), top = pill + ways.dock.over, high = over ? top + 26 : pill + 28
        return LinearGradient(stops: [.init(color: .paper.opacity(0), location: 0), .init(color: .paper, location: over ? 1 - (text.isAccessibilitySize ? top : pill) / high : mini ? 0.78 : 0.72)], startPoint: .top, endPoint: .bottom)
            .frame(height: high).allowsHitTesting(false)
    }

    private func tabs(_ mini: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Place.allCases, id: \.self) { place in if !mini || place == ways.place { tab(place, mini).transition(.opacity) } }
        }
        .padding(4).frame(maxWidth: mini ? Size.places : .infinity).frame(height: Size.places).floats(in: .capsule)
    }

    private func tab(_ place: Place, _ mini: Bool) -> some View {
        let on = place == ways.place, waits = place == .inbox ? phone.waits : 0
        return Button { if mini { ways.dock.mini = false } else { ways.go(Ways.root(place)) } } label: {
            VStack(spacing: 1) {
                FixedIcon(place.icon, 26)
                if !mini { Text(place.words).type(.tab).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(.ink).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if on { Capsule().fill(.washDeep).matchedGeometryEffect(id: "here", in: space) } }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(place.words).accessibilityValue(waits > 0 ? W.waits(waits) : "").accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityShowsLargeContentViewer { Label { Text(place.words) } icon: { FixedIcon(place.icon) } }
    }
}

/// The same on a wide screen: a column at the side, with New over the places and the pill at its foot. It is as wide as the names of the places need with
/// the letters they have
struct PlacesColumn: View {
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { ways.go(.new()) } label: { Named(W.newChat, .pen) }.buttonStyle(TintedButton(wide: true)).padding(.bottom, 12)
            ForEach(Place.allCases, id: \.self) { place in
                let on = place == ways.place, waits = place == .inbox ? phone.waits : 0
                Button { ways.go(Ways.root(place)) } label: {
                    HStack(spacing: Space.beside) { FixedIcon(place.icon); Text(place.words).type(.strong); Spacer(minLength: 0) }
                        .foregroundStyle(.ink).padding(.horizontal, Space.inside).frame(minHeight: 52).background { if on { Capsule().fill(.washDeep) } }.contentShape(.capsule)
                }
                .buttonStyle(CardButton())
                .accessibilityLabel(place.words).accessibilityValue(waits > 0 ? W.waits(waits) : "").accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
            NowPill().frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity) // its words don't count: they take the lines they need
        }
        .padding(.top, 24).padding([.horizontal, .bottom], Space.float)
        .frame(minWidth: 288).fixedSize(horizontal: true, vertical: false).background(.paper)
        .overlay(alignment: .trailing) { Color.edge.frame(width: 1).ignoresSafeArea() }
        .sensoryFeedback(.selection, trigger: ways.place)
    }
}

/// What goes on, in one pill over the places: in the Inbox who is at work, and on every place that none of the person's computers can be reached. One
/// agent's leads to its chat, several open as a list.
struct NowPill: View {
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var opens = false

    /// Whether there is anything to say
    static func says(_ phone: Phone, in place: Place) -> Bool { isAway(phone) || (place == .inbox && !phone.working.isEmpty) }
    // While another computer is there, what belongs to the one that is off says so itself
    private static func isAway(_ phone: Phone) -> Bool {
        let away = Strip.lasts(phone, nil)
        return !away.isEmpty && away.count == phone.computers.count(where: \.listed)
    }

    var body: some View {
        ZStack {
            if Self.isAway(phone) { AwayPill(all: true) } else if ways.place == .inbox, !phone.working.isEmpty { atWork(phone.working) }
        }
        .catches()
        .sheet(isPresented: $opens) { AtWork { opens = false } }
    }

    @ViewBuilder private func atWork(_ all: [Chat]) -> some View {
        if all.count == 1 { one(all[0]) } else {
            Button { opens = true } label: {
                GoesOn(W.atWork(all.count), all.map(\.title).joined(separator: ", "), in: .work) {
                    HStack(spacing: -4) { ForEach(all.prefix(2)) { Logo($0.agent) } }.foregroundStyle(.ink).frame(width: Size.ring, height: Size.ring)
                }
            }
            .buttonStyle(.plain).transition(.floats(still: still))
        }
    }

    // Once, whoever comes back only to see how far it is, is asked whether the lock screen shall say that
    private func one(_ chat: Chat) -> some View {
        let lock = phone.lockScreen, suits = lock.suits(chat), offers = lock.offer == chat.id
        func pill(floats: Bool) -> GoesOn<AgentRing, EmptyView> { GoesOn(chat.title, chat.stands?.title ?? W.working, in: .work, floats: floats) { AgentRing(chat) } }
        return ZStack {
            if offers { LockOffer(pill: pill(floats: false)) { ways.go(.chat(chat.id)) }.transition(.opacity) } else {
                Button { ways.go(.chat(chat.id)) } label: { pill(floats: true) }.buttonStyle(.plain).transition(.opacity)
            }
        }
        .animation(still ? .ease : .grow, value: offers).transition(.floats(still: still))
        // For a moment there is only what was kept, until the computer has said what is so now
        .task(id: suits) { if suits, (try? await Task.sleep(for: .seconds(2))) != nil { lock.offers(chat) } }
    }
}

/// Several agents at work: their chats, in a sheet
private struct AtWork: View {
    let close: () -> Void
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    var body: some View {
        SheetPage(W.isAtWork, fits: true) {
            ForEach(phone.working) { chat in
                Button { close(); ways.go(.chat(chat.id)) } label: {
                    ListRow(chat.title, chat.stands?.title, in: .work, at: chat.id, lead: { AgentRing(chat) })
                }
                .buttonStyle(RowButton())
            }
        }
        .onChange(of: phone.working.isEmpty) { if phone.working.isEmpty { close() } }
    }
}

extension Place {
    var words: String {
        switch self {
        case .inbox: W.inbox
        case .chats: W.chats
        case .projects: W.projects
        }
    }
    var icon: AppIcon.Name {
        switch self {
        case .inbox: .inbox
        case .chats: .chat
        case .projects: .folder
        }
    }
}
