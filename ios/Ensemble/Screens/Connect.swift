import SwiftUI

/// Connecting this phone to a computer: the first start, the number that the computer shows, the camera at the code beside it, and what can stand in the
/// way, each with what the person can do about it.
struct ConnectScreen: View {
    /// A code that came in a link, by the camera, or for a number that was typed
    @Binding var code: String?
    @Environment(Phone.self) private var phone
    @State private var stage = Stage.open
    /// The code for a number that was typed. Nobody asks about it: whoever typed it has said by it that the computer is theirs. Any link can bring another
    /// one, so there nothing is called before the person has said so (`asks`).
    @State private var link: String?
    @State private var asks = false
    /// The computers it is connected to already
    @State private var has = ""
    /// What was true of the connection when it was begun: the page stays as it was until all of it is there
    @State private var before: Account.State?
    @State private var path: [Next] = []

    enum Next: Hashable { case number, camera }
    enum Stage: Equatable {
        case open
        /// `to`: the computer's name
        case ask(to: String), connecting(to: String), trouble(String, words: String)
    }

    var body: some View {
        NavigationStack(path: $path) {
            first.background(.paper).withoutBar().navigationDestination(for: Next.self) { next in
                switch next {
                case .number: StartLeaf(title: W.numberTitle, barred: true) { number(writes: true) }
                case .camera: CodeCamera(found: found)
                }
            }
        }
        .onChange(of: code, initial: true) { came() }
        .sheet(isPresented: Binding { asks } set: { if !$0 { leave() } }) { about.interactiveDismissDisabled(isGoing) }
    }

    @ViewBuilder private var first: some View {
        switch before ?? phone.account.state {
        case .newer: StartLeaf(title: W.newerTitle(name(.newer)), lead: W.newerBody) {}
        case .older: StartLeaf(title: W.olderTitle(name(.older)), lead: W.olderBody) {}
        case .again: StartLeaf(title: W.connect, lead: W.pairAgain) { Unsent(); number() }
        case .removed: StartLeaf(title: W.removedTitle, lead: W.removedBody) { Unsent(); number() }
        case .none:
            SignInStart { path = [.number] } number: {
                number()
                StartLinks().padding(.top, 24)
            }
        // It is connected, and a link has brought a code: the sheet asks about it
        default: Color.clear
        }
    }
    private func name(_ state: Computer.State) -> String { phone.computers.first { $0.state == state }?.name ?? "" }

    private func number(writes: Bool = false) -> some View {
        NumberField(writes: writes, stands: isTyped ? said : nil, found: typed, again: begin, camera: { path.append(.camera) }) {
            if isTyped, case .trouble = stage { (stage, code) = (.open, nil) }
        }
    }

    // What has come of the number, under it
    private var said: NumberField.Says? {
        switch stage {
        case .connecting(let to): return .init(words: to.isEmpty ? W.connecting : W.connectingTo(to))
        case .trouble(let code, let words):
            let (title, body) = Self.trouble(code, words, offline: phone.isOffline)
            return .init(words: sentences(title, body), wrong: !Self.isStillGood(code), again: Self.isStillGood(code))
        default: return nil
        }
    }

    private var isTyped: Bool { code != nil && code == link }
    private var isGoing: Bool { if case .connecting = stage { true } else { false } }

    // The same of a code, and before it whether the computer is theirs
    @ViewBuilder private var about: some View {
        switch stage {
        case .open: EmptyView()
        case .ask(let to), .connecting(let to):
            SheetPage(to.isEmpty ? W.connecting : W.codeTitle(to), fits: true) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(has.isEmpty ? W.codeBody : W.codeNow(has)).type(.body).foregroundStyle(.ink)
                    Text(W.goesTo).type(.body).foregroundStyle(.ink2)
                    Text(W.codeOwn).type(.body).foregroundStyle(.ink2)
                }
                .padding(.horizontal, Space.edge)
                Ends {
                    Button(isGoing ? W.connecting : W.codeYes, action: begin).buttonStyle(MainButton(wide: true))
                    Button(has.isEmpty ? W.cancel : W.codeNo(has), action: leave).buttonStyle(TintedButton(wide: true))
                }
                // Another link may have brought another one meanwhile
                .onceRead(code).disabled(isGoing)
            }
        case .trouble(let code, let words):
            let (title, body) = Self.trouble(code, words, offline: phone.isOffline)
            SheetPage(title, fits: true) {
                if !body.isEmpty { Text(body).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge) }
                Ends {
                    if Self.isStillGood(code) { Button(W.tryAgain, action: begin).buttonStyle(MainButton(wide: true)) }
                    Button(W.close, action: leave).buttonStyle(TintedButton(wide: true))
                }
            }
        }
    }

    /// The code may be tried once more after these
    private static func isStillGood(_ code: String) -> Bool { code == "away" || code == "unreachable" }
    private static func trouble(_ code: String, _ words: String, offline: Bool) -> (String, String) {
        switch code {
        case "used", "expired": (W.usedTitle, W.usedBody)
        case "refused": (W.refusedTitle, W.usedBody)
        case "bad_code": (W.badTitle, W.usedBody)
        case "away": (W.awayTitle, W.awayBody)
        case "unreachable": (offline ? W.offline : W.failed, W.offPair)
        default: (W.failed, words)
        }
    }

    private func came() {
        guard let code, !isTyped else { return }
        guard let to = phone.readCode(code) else { return begin() }   // it says what is wrong with it
        Task {
            has = W.names(await phone.already().map(\.name))
            (stage, asks) = (.ask(to: to), true)
        }
    }
    private func typed(_ its: String) {
        (link, code) = (its, its)
        begin()
    }
    private func found(_ text: String) {
        if code == text { came() } else { code = text }
    }
    // Back to where the code came from. What the sheet says stays in it while it goes down
    private func leave() {
        (asks, code) = (false, nil)
        if path.last == .camera { path.removeLast() }
    }

    private func begin() {
        guard let code else { return }
        let to = phone.readCode(code) ?? ""
        (stage, before, asks) = (.connecting(to: to), phone.account.state, !isTyped)
        Task {
            do {
                try await phone.pair(code, name: phoneName)
                if phone.notify.state == .off { phone.keep.tip = to }
                await phone.wake()
                (asks, self.code) = (false, nil)
            } catch {
                let e = error as? LinkError
                (stage, before) = (.trouble(e?.code ?? "", words: e?.words ?? ""), nil)
            }
        }
    }
}

/// What the person had written and no computer has
private struct Unsent: View {
    @Environment(Phone.self) private var phone
    @State private var copied = false

    var body: some View {
        let left = phone.unsent
        if !left.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(W.removedKept).type(.small).foregroundStyle(.ink2)
                ForEach(left.indices, id: \.self) { Text(left[$0]).type(.body).foregroundStyle(.ink).textSelection(.enabled) }
                Button(copied ? W.copied : W.copy) { copy(left.joined(separator: "\n\n")); copied = true }.buttonStyle(LinkButton())
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.top, Space.inside).padding(.bottom, 4)
            .washed(in: .rect(cornerRadius: Radius.box, style: .continuous)).padding(.top, 24)
        }
    }
}

/// The field for the number that a computer shows, a cell for each digit; the camera at the code beside it; and where to find it. The eighth digit sends
/// it, once: the number has only a few tries. What was wrong with it is said right under it. Over it stands where the person's words
/// will go, to be read before the number is typed. `found` gets the computer's link.
struct NumberField: View {
    struct Says: Equatable { var words = "", wrong = false, again = false }

    /// It is all there is to do on the page: the keyboard is there at once
    let writes: Bool
    /// What came of the link, for as long as nothing else is typed
    let stands: Says?
    let found: (String) -> Void
    let again: () -> Void
    let camera: () -> Void
    /// Another number is being typed
    let begins: () -> Void
    @Environment(Phone.self) private var phone
    @FocusState private var focused: Bool
    @State private var text = ""
    /// The digits that were in it at the last change
    @State private var had = ""
    @State private var busy = false
    @State private var own = Says()
    @State private var shows = false

    var body: some View {
        let says = own == Says() ? stands ?? own : own
        VStack(alignment: .leading, spacing: 0) {
            Text(W.goesTo).type(.body).foregroundStyle(.ink2).padding(.top, 12)
            field.padding(.top, 32).padding(.bottom, 8)
            if !says.words.isEmpty {
                Text(says.words).type(.body).foregroundStyle(says.wrong ? Color.fail : .ink2).accessibilityAddTraits(.updatesFrequently)
            }
            if says.again { Button(W.tryAgain) { own.again ? send() : again() }.buttonStyle(MainButton(wide: true)).padding(.vertical, 8) }
            // Beside each other where they fit: under them is the keyboard
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { links }
                VStack(alignment: .leading, spacing: 0) { links }
            }
            if shows {
                ForEach(W.howToNumber.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: "\(i + 1)").type(.head)
                        Text(W.howToNumber[i]).type(.body)
                    }
                    .padding(.vertical, 4).accessibilityElement(children: .combine)
                }
                .foregroundStyle(.ink2).transition(.opacity)
            }
        }
        .sensoryFeedback(.error, trigger: says) { $1.wrong }
        .task { if writes { focused = true } }
    }

    @ViewBuilder private var links: some View {
        if CodeCamera.works { Button(W.useCamera, action: camera).buttonStyle(LinkButton()) }
        Button(W.numberWhere) { withAnimation(.settle) { shows.toggle() } }.buttonStyle(LinkButton())
    }

    private var field: some View {
        let digits = Array(had)
        return ZStack {
            HStack(spacing: 6) {
                ForEach(0..<8, id: \.self) { i in
                    let shape = RoundedRectangle(cornerRadius: Radius.cell, style: .continuous)
                    if i == 4 { Color.clear.frame(width: 4, height: 1) }   // two groups of four
                    Text(verbatim: i < digits.count ? String(digits[i]) : " ").type(.title).asTitle().foregroundStyle(.ink)
                        .frame(maxWidth: 42).frame(height: 60).background(.wash, in: shape)
                        .overlay { if focused, i == min(7, digits.count) { shape.strokeBorder(.youInk, lineWidth: 2) } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            // It takes what is typed and is itself not seen
            TextField(W.numberField, text: $text, prompt: Text(verbatim: "")).textFieldStyle(.plain).digitKeys().foregroundStyle(.clear).tint(.clear).focused($focused)
        }
        .contentShape(.rect).onTapGesture { focused = true }
        .onChange(of: text) { typed() }
        .onChange(of: stands) { if stands?.wrong == true { empty() } }
    }

    private func typed() {
        // While one is on its way the next has to wait
        let now = busy ? had : String(text.filter { $0.isASCII && $0.isNumber }.prefix(8))
        if text != now { text = now }
        guard now != had else { return }   // a ninth digit, say
        had = now
        own = Says()
        if !now.isEmpty { begins() }
        if now.count == 8 { send() }
    }
    private func empty() { (text, had) = ("", "") }

    private func send() {
        guard !busy else { return }
        busy = true
        own = Says(words: W.connecting)
        Task {
            do {
                let link = try await phone.linkFor(number: had)
                own = Says()
                found(link)
            } catch {
                let e = error as? LinkError
                switch e?.code {
                // The number may still be good after these: it stays, to be sent once more
                case "busy": own = Says(words: W.numberBusy, again: true)
                case "unreachable": own = Says(words: phone.isOffline ? W.offline : W.numberNoAnswer, again: true)
                default:
                    empty()
                    own = Says(words: e?.code == "wrong" ? W.numberWrong(e?.left ?? 0) : e?.code == "gone" ? W.numberGone : e?.code == "none" ? W.numberNone : W.failed, wrong: true)
                }
            }
            busy = false
        }
    }
}

/// Right after connecting, once: whether this phone may ring. Until it does or the person says no, so also when the app was closed in between.
struct BellScreen: View {
    @Environment(Phone.self) private var phone
    @State private var goes = false

    var body: some View {
        let its = phone.keep.tip ?? "", first = phone.inbox.first
        Paper {
            VStack(alignment: .leading, spacing: 0) {
                Text(W.addCame(its.isEmpty ? phone.any.name : its)).type(.body).foregroundStyle(.done)
                Heading(W.notifyAsk).padding(.vertical, 12)
                Text(W.notifyBody).type(.body).foregroundStyle(.ink2)
                HStack(spacing: Space.beside) {
                    AppMark(size: 36)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(first?.title ?? PRODUCT).type(.strong)
                        Text(first?.status.title ?? W.waits(0)).type(.small)
                    }
                    .lineLimit(2).foregroundStyle(.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 14)
                .background { RoundedRectangle(cornerRadius: Radius.box, style: .continuous).fill(.raised).lifted(.card) }
                .padding(.top, 36).accessibilityHidden(true)
                if let said = phone.notify.said { Text(said).type(.body).foregroundStyle(.fail).padding(.top, 24).announced(said) }
            }
            .padding(.horizontal, Space.edge).padding(.top, 48).padding(.bottom, 24)
        }
        .foot(away: false) {
            VStack(spacing: Space.card) {
                Button(W.notify) {
                    goes = true
                    Task {
                        await phone.notify.turnOn()
                        goes = false
                        settled()
                    }
                }
                .buttonStyle(MainButton(wide: true)).disabled(goes)
                Button(W.notNow, action: ends).buttonStyle(TintedButton(wide: true))
            }
            .frame(maxWidth: Logins.width).padding(.horizontal, Space.edge).padding(.top, Space.card)
        }
        .watching(.inbox)
        // Turned off in the phone's own settings, say, since the app was closed here
        .onChange(of: phone.notify.state, initial: true) { settled() }
    }

    // It rings, or it can't. While it is under way it only seems to ring already: when that fails the page says so
    private func settled() { if !goes, phone.notify.state != .off { ends() } }
    private func ends() { phone.keep.tip = nil }
}
