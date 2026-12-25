import SwiftUI

/// The page on which the person judges what an agent made, a step's or one that an agent asks about: a film or pictures lie on a dark table, and on the
/// paper under it, on a phone on its side beside it, stands which draft it is, what is asked and what was said. A text is the paper itself. Once it is
/// answered its picture goes down into the pill, and the page it came from is back.
struct DraftPage: View {
    let desk: StepDesk?
    let way: Way
    let title: String
    /// In place of a draft: why there is none
    var says: String?
    @Environment(Ways.self) private var ways
    @Environment(\.verticalSizeClass) private var tall
    @Environment(\.accessibilityReduceMotion) private var still
    /// How high the page is without the keyboard, and what there is of it now
    @State private var whole: CGFloat = 0
    @State private var room = CGSize.zero
    @State private var foot: CGFloat = 0
    /// A line of the drafts' names, and one of what is asked
    @ScaledMetric(relativeTo: .title) private var name: CGFloat = 32
    @ScaledMetric(relativeTo: .body) private var line: CGFloat = 24
    @State private var lies = Lying()
    @State private var full = false

    var body: some View {
        let subject = desk?.subject ?? StepDesk.Subject.none, onTable = subject.onTable, beside = onTable && tall == .compact
        let layout = beside ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        layout {
            // Without a height to go by nothing is drawn yet, so nothing jumps
            if let desk, whole > 0 {
                if onTable { table(desk, subject, beside).layoutPriority(beside ? 0 : 1) }
                leaf(desk, onTable, beside)
            } else if desk == nil, let says { Nothing(says) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
        .background { Color.clear.ignoresSafeArea(.keyboard).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { whole = $0 } }
        .background(onTable ? Color.stage : .paper)
        .draftBar(title, dark: onTable, close: ways.back, opens: opens, full: desk?.isFilm == true && onTable ? { full = true } : nil)
        .animation(still ? nil : .settle, value: desk?.writes)
        .sensoryFeedback(.success, trigger: desk?.answers ?? 0)
        .sensoryFeedback(.error, trigger: desk?.problem) { $1 != nil }
    }

    /// The chat it is in, for who hasn't come from there
    private var opens: (() -> Void)? {
        guard let chat = desk?.chat, !chat.isEmpty, ways.paths[ways.place]?.dropLast().last != .chat(chat) else { return nil }
        return { ways.go(.chat(chat)) }
    }

    // ---------- the table ----------

    private func table(_ desk: StepDesk, _ subject: StepDesk.Subject, _ beside: Bool) -> some View {
        let version = desk.front?.version ?? "", most = beside ? CGFloat.infinity : whole * 0.54
        let free = beside ? CGSize(width: room.width - side, height: room.height) : CGSize(width: room.width, height: room.height - least(desk))
        return Group {
            switch subject {
            case .film(let path): DraftFilm(desk: desk, path: path, most: most, free: free, lies: lies, full: $full).id("\(path)|\(version)")
            case .pictures(let paths): PicturesView(desk: desk, paths: paths, most: most, free: free, lies: lies).id(version)
            case .text, .none: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: beside ? .infinity : nil, alignment: .top).environment(\.colorScheme, .dark)
    }

    // ---------- the paper ----------

    /// How wide it is beside the table
    private var side: CGFloat { max(290, room.width / 2.55) }
    /// How much of it stays free under the table: what stands at its foot, and over that which draft it is and what is asked, of which one line more than
    /// can be seen says that it goes on. While a note is written, only the note
    private func least(_ desk: StepDesk) -> CGFloat { foot + (desk.writes ? 10 : 30 + max(Size.touch, name) + 2.5 * line) }

    private func leaf(_ desk: StepDesk, _ onTable: Bool, _ beside: Bool) -> some View {
        let shape = Leaf(onTable: onTable, beside: beside)
        return ScrollViewReader { to in
            ScrollView { StepWords(desk: desk).frame(maxWidth: Size.column, alignment: .leading).frame(maxWidth: .infinity) }
                .scrollDismissesKeyboard(.interactively)
                .overlay { SaidOnPaper(saying: desk.saying) }
                // The foot has the pill about the connection in it, since its height counts
                .foot(away: false) { StepFoot(desk: desk) { answered(desk) }.asWideAsText().fixedSize(horizontal: false, vertical: true).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { foot = $0 } }
                // The passage that is written about is seen over the keyboard
                .onChange(of: desk.notes.writing?.id) {
                    if !onTable, let line = StepDesk.line(desk.notes.writing?.place) { withAnimation(still ? nil : .settle) { to.scrollTo(line, anchor: UnitPoint(x: 0.5, y: 0.1)) } }
                }
                .onChange(of: desk.saying.stood) { if let note = desk.saying.landed { withAnimation(still ? nil : .settle) { to.scrollTo(note) } } }
        }
        .leaves()
        .speaks(desk.saying, hold: desk.saysHow, away: full) { desk.begin() }
        .background(.paper, in: shape).clipShape(shape)
        .frame(width: beside ? side : nil).frame(minHeight: onTable && !beside ? least(desk) : 0, maxHeight: .infinity)
    }

    /// The picture goes down into the pill; a text has none and is only closed
    private func answered(_ desk: StepDesk) {
        guard ways.here == way else { return }
        if let path = desk.face, lies.at.width > 0 { ways.sink(Falls(chat: desk.chat, path: path, from: lies.at)) } else { ways.back() }
    }
}

private extension StepDesk.Subject {
    var onTable: Bool {
        switch self {
        case .film, .pictures: true
        case .text, .none: false
        }
    }
}

/// The film of a draft: its picture, the way through it with the notes at their seconds, where it stands, and its sound
private struct DraftFilm: View {
    let desk: StepDesk
    let path: String
    let most: CGFloat
    let free: CGSize
    let lies: Lying
    @Binding var full: Bool
    @State private var film: FilmPlayer?
    @Namespace private var space

    var body: some View {
        VStack(spacing: 0) {
            if let film {
                let pins = desk.pins, poster = desk.face, writing = desk.notes.writing
                // The note says its second itself, so the line that does goes first where the keyboard leaves too little room
                let tight = writing != nil && free.height < free.width / Shapes.ratio(film.size ?? Shapes.of(desk.chat, poster)) + Strips.film
                FilmStage(film: film, poster: poster, most: most, marks: desk.writes, pins: pins, hint: writing != nil && StepDesk.spot(writing?.place) == nil ? W.tapWhere : nil, elsewhere: full, speaks: desk.saying.now != nil) { desk.mark($0) }
                    .grows("film", in: space).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { lies.at = $0 }
                FilmStrip(film: film, pins: pins, onpin: opens, onmove: desk.moved).overlay { SayTail(saying: desk.saying, film: film) }.padding(.horizontal, Space.float).padding(.top, 12).padding(.bottom, tight ? 12 : 0)
                if !tight { FilmTime(film: film).padding(.bottom, 6) }
            }
        }
        .cover($full, from: "film", in: space) { if let film { FilmFull(film: film, poster: desk.face, desk: desk) { full = false }.onDisappear { if full { film.rest() } } } }
        .onAppear(perform: begin)
        .onChange(of: film?.version) { desk.shown(path, film?.version) }
        .onDisappear { if !full { film?.rest() } }
    }

    private func begin() {
        let its = film ?? FilmPlayer(desk.phone, chat: desk.chat, path: path, seconds: desk.front?.seconds)
        its.onstart = { [desk] in desk.close(drop: false) }
        desk.hold(its)
        // A note that was begun is there again at its second, and another draft stands where the one before did
        if let at = desk.notes.writing?.at ?? (film == nil ? desk.second : nil) { its.seek(at) }
        film = its
        Task { await its.open() }
    }

    private func opens(_ pin: Pin) {
        if desk.takesNotes, let note = desk.notes.list.first(where: { $0.id == pin.id }) { desk.edit(note) }
    }
}
