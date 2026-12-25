import SwiftUI

/// What waits for the person, over the printed sky. The first thing is a card with a heron on it, and is answered from there; the others follow as rows.
/// When the last of them is answered the clouds sink, and the sky is clear.
struct InboxScreen: View {
    @Environment(Phone.self) private var phone
    /// Something has waited since the app was opened: only then the clouds are seen to go
    @State private var had = false

    var body: some View {
        let known = phone.known.contains(.inbox), clear = known && phone.waits == 0
        ZStack {
            if clear { ClearSky(sinks: had).transition(.opacity) } else { Waits(known: known).transition(.opacity) }
        }
        .animation(.settle, value: clear)
        .onChange(of: phone.waits, initial: true) { if phone.waits > 0 { had = true } }
        .watching(.inbox, .chats, .asks)
        .unseen(unless: known)
        .modifier(SaysNew())
    }
}

// Something new that waits is also said, for who can't see it come
private struct SaysNew: ViewModifier {
    @Environment(Phone.self) private var phone
    func body(content: Content) -> some View {
        content.onChange(of: phone.inbox.count) { had, k in
            if k > had, phone.known.contains(.inbox) { AccessibilityNotification.Announcement(W.waits(k)).post() }
        }
    }
}

// Nothing waits: what comes to the person next, when that is known, and a heron in the air for each agent at work
private struct ClearSky: View {
    let sinks: Bool
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    var body: some View {
        let asleep = Strip.sleeps(phone)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageHead(W.waits(0)).padding(.bottom, 24)
                Group {
                    if let (step, chat) = next {
                        Button { ways.go(.chat(chat.id)) } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(W.nextForYou).type(.body)
                                Balanced { Text(W.nextIn(step, chat.title)).type(.strong) }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain).accessibilityLabel(W.calmNext(step, chat.title))
                    } else { Balanced { Text(W.calm).type(.body) } }
                }
                .multilineTextAlignment(.leading).foregroundStyle(.ink).frame(maxWidth: 292, minHeight: Size.touch, alignment: .topLeading)
                .padding(.horizontal, Space.edge).padding(.top, 12)
            }
            .frame(maxWidth: Size.column, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { Sky(.clear(flying: asleep ? 0 : min(3, phone.working.count), asleep: asleep), sinks: sinks).ignoresSafeArea() }
        .root()
    }

    private var next: (step: String, chat: Chat)? {
        phone.working.lazy.compactMap { c in c.workflow?.steps.flat.first { !$0.over && $0.ask?.isEmpty == false }.map { ($0.label, c) } }.first
    }
}

/// The reviews agents wait on, and all else that waits, the newest first
private struct Waits: View {
    let known: Bool
    @Environment(Phone.self) private var phone
    @Environment(\.edges) private var edges
    @Environment(\.dynamicTypeSize) private var text
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let all = phone.asks.list.map { Waiting($0, phone) } + phone.inbox.map { Waiting($0, phone) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Its foot is where the heron stands, beside the words, and under them where they are very large
                PageHead(known ? W.waits(all.count) : "").contentTransition(.opacity)
                    .padding(.bottom, text.isAccessibilitySize ? 88 : 24).frame(minHeight: 142, alignment: .top)
                if let first = all.first {
                    Perch(x: first).id(first.id)
                        .transition(.asymmetric(insertion: .floats(from: 40, still: still), removal: .opacity))
                }
                ForEach(all.dropFirst()) { WaitRow(x: $0) }
            }
            .frame(maxWidth: Size.column, alignment: .leading).frame(maxWidth: .infinity)
            .background(alignment: .top) { Sky(.behind).offset(y: -edges.top) }
            .animation(.rise, value: all.map(\.id))
        }
        .scrolledByHand()
        .background(.paper)
        .root()
    }
}

/// A thing that waits, whatever it is, as it is said here
private struct Waiting: Identifiable {
    let id: String
    let title: String
    /// Under its title, in a row and in the card
    let row: String, says: String
    /// The card's button. Without one nothing can be done here
    var button: String?
    var film = false
    var chat: String?
    var picture: String?
    /// Where a press leads
    var way: Way?
    /// What can be answered where it stands
    var question: Question?
    var isPermission = false
    /// A post that goes out by itself, by its id
    var stops: String?

    /// It opens out of its picture
    var grows: Bool { if case .step = way { picture != nil } else { false } }

    init(_ x: Asked, _ phone: Phone) {
        let name = Reviewed.called(x.msg.path)
        id = x.id
        title = phone.chats.first { $0.id == x.msg.thread_id }?.title ?? name
        row = x.msg.why.isEmpty ? W.ready(name) : x.msg.why
        says = row
        (button, way) = (W.look, .review(x.id))
    }

    init(_ x: InboxItem, _ phone: Phone) {
        let st = x.status
        (id, title, chat, film) = (x.id, x.title, x.chat, x.step?.isFilm == true)
        let opens = x.chat.map(Way.chat), drafts = x.chat.flatMap { chat in x.step.map { Way.step(chat: chat, step: $0.id) } }
        switch x.kind {
        case .step:
            let notes = x.chat.flatMap { chat in x.step.map { phone.notes.get(chat, $0.id).list.count } } ?? 0
            let what = x.step?.whatWaits ?? "", asks = notes > 0 ? W.notSent(notes) : st.line
            row = notes > 0 ? asks : x.step?.round?.look?.isEmpty == false ? st.line : st.title
            says = !what.isEmpty && (film || what != x.title) ? sentences(what, asks) : asks.isEmpty ? st.title : asks
            (button, picture, way) = (st.button ?? W.open, x.picture, drafts ?? opens)
        case .question, .permission:
            row = x.question?.words ?? st.line
            says = row
            (button, way, isPermission) = (W.open, opens, x.kind == .permission)
            if phone.account.may { question = x.question }
        case .stopped, .paused:
            // Without a workflow there is no step that says where, and why it stopped is all there is to say
            row = x.step == nil ? sentences(st.title, st.line) : st.title
            says = row
            (button, way) = (W.open, opens)
        case .plan:
            (row, says) = (st.title, st.title)
            (button, way) = (W.read, opens)
        case .finished:
            (row, says) = (st.line, st.line)
            (button, picture, way) = (st.button ?? W.open, x.step?.round?.picture ?? x.step?.picture, drafts ?? opens)
        case .card:
            row = st.title.isEmpty ? st.line : st.title
            says = row
            (button, way) = (W.open, opens)
        case .post:
            (row, says) = (st.title, st.title)
            film = x.picture?.contains("#t=") == true
            (button, picture, way) = (W.open, x.picture, opens)
            if x.stands == .goes, phone.account.may { stops = x.post }
        case .run:
            // A run of a schedule that waits for its tool. It has no chat yet, and a tool gets what it needs at the computer
            row = sentences(st.title, st.line)
            says = row
        }
    }
}

/// The first thing, on a card. The heron on it looks up to the person: somebody waits for them
private struct Perch: View {
    let x: Waiting
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        Group {
            if let question = x.question, let chat = x.chat { asks(question, chat) } else if x.stops != nil { GoesOut(x: x, first: true) } else if let way = x.way {
                Button { ways.go(way, grows: x.grows) } label: {
                    CardFace(x: x) { if let button = x.button { PillFace(button, icon: x.film && button == W.look ? .play : nil, wide: text.isAccessibilitySize) } }
                }
                .buttonStyle(CardButton())
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                .accessibilityLabel("\(x.title). \(phone.spoken(x.id))\(x.says) \(x.button ?? "")")
            } else { CardFace(x: x) {}.accessibilityElement(children: .combine) }
        }
        .padding(.horizontal, Space.card)
        .overlay(alignment: .topTrailing) { Heron(.asks).padding(.trailing, 20).alignmentGuide(.top) { $0[.bottom] - 9 } }
        .padding(.bottom, Space.inside)
    }

    private func asks(_ question: Question, _ chat: String) -> some View {
        let its = phone.whose(chat), refused = phone.outbox.of(chat).last { $0.error != nil && $0.with["request"]?.string == question.id }?.error
        return VStack(alignment: .leading, spacing: Space.card) {
            Asking(question, chat: chat, may: x.isPermission, from: its.called.isEmpty ? x.title : "\(x.title) · \(its.called)") {}
            // An answer that the computer didn't take: the question stands here again, and why
            if let refused { Text(refused.words.isEmpty ? W.notTaken(its.called) : refused.words).type(.small).foregroundStyle(.fail) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding([.horizontal, .bottom], Space.inside).padding(.top, 24).onCard()
    }
}

/// What the card shows: the picture from side to side, whose it is, what there is to say, and the button beside it
private struct CardFace<Acts: View>: View {
    let x: Waiting
    var trouble: String?
    @ViewBuilder let acts: Acts
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let path = x.picture, let chat = x.chat, let way = x.way {
                Color.wash.aspectRatio(16 / 9, contentMode: .fit).overlay { Picture(chat: chat, path: path) }.clipped().grows(to: way)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(x.title).type(.title).foregroundStyle(.ink).lineLimit(text.lines(3)).accessibilityAddTraits(.isHeader)
                let words = SaysWhere(trouble ?? x.says, in: trouble == nil ? .ink2 : .fail, at: x.id).type(.body).frame(maxWidth: .infinity, alignment: .leading)
                if text.isAccessibilitySize { VStack(alignment: .leading, spacing: Space.float) { words; acts } } else { HStack(spacing: Space.float) { words; acts } }
            }
            .multilineTextAlignment(.leading).padding([.horizontal, .top], Space.inside).padding(.bottom, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading).onCard()
    }
}

/// The others, each with its picture at the end
private struct WaitRow: View {
    let x: Waiting
    @Environment(Ways.self) private var ways

    var body: some View {
        if x.stops != nil { GoesOut(x: x, first: false) } else if let way = x.way {
            Button { ways.go(way, grows: x.grows) } label: {
                ListRow(x.title, x.row, strong: true, lines: 2, at: x.id, tail: {
                    if let path = x.picture, let chat = x.chat { Thumb(chat: chat, path: path).grows(to: way, radius: Radius.thumb) }
                })
            }
            .buttonStyle(RowButton())
        } else { ListRow(x.title, x.row, strong: true, lines: 4, at: x.id) }
    }
}

/// A post that goes out by itself has its Stop here, as the card and as a row; a press on the rest opens its chat
private struct GoesOut: View {
    let x: Waiting
    let first: Bool
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @State private var stopping = false
    /// Why it didn't stop
    @State private var trouble: String?

    var body: some View {
        Group {
            if first { CardFace(x: x, trouble: trouble) { button } } else {
                ListRow(x.title, trouble ?? x.row, in: trouble == nil ? .ink2 : .fail, strong: true, lines: 4, at: x.id, tail: { button })
            }
        }
        .contentShape(.rect).onTapGesture(perform: open)
        .accessibilityElement(children: .contain).accessibilityAction(named: W.openChat, open)
        .sensoryFeedback(.error, trigger: trouble) { $1 != nil }
    }

    private var button: some View { Button(stopping ? W.stopping : W.stop, action: stop).buttonStyle(TintedButton(low: !first)).disabled(stopping).onceRead(x.id) }

    private func open() { if let way = x.way { ways.go(way) } }
    private func stop() {
        (stopping, trouble) = (true, nil)
        Task {
            do { try await phone.ask("publish.cancel", ["post": .string(x.stops ?? "")]) } catch {
                let e = error as? Refused
                trouble = e?.code == "away" || e?.code == "lost" ? W.stopNeeds(phone.whose(x.id).called) : e.flatMap { $0.words.isEmpty ? nil : $0.words } ?? W.failed
                stopping = false
            }
        }
    }
}
