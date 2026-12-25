import SwiftUI

/// The foot of a draft: what the person can answer now, or the note that is being written. `leaves`: it is answered, and the page has nothing more to say
struct StepFoot: View {
    let desk: StepDesk
    let leaves: () -> Void
    @Environment(Ways.self) private var ways
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        VStack(spacing: Space.card) {
            if desk.writes { NoteBox(desk: desk) } else {
                // Large letters leave the film no room beside it here, so then it stands on the paper (StepWords)
                if !text.isAccessibilitySize { AwayPill().padding(.horizontal, Space.float).givesWay(to: desk.saying) }
                if let foot = desk.foot { acts(foot).transition(.opacity) }
            }
        }
    }

    @ViewBuilder private func acts(_ foot: StepDesk.Foot) -> some View {
        switch foot {
        case .answer: answer
        case .kept(_, _, let entry): if let entry { Beside { Button { desk.takeBack(entry) } label: { Half(W.takeBack) }.buttonStyle(TintedButton()).onceRead(entry.id) } }
        case .newer(_, _, let button, let film): Beside { Button { desk.show(desk.step?.round) } label: { Half(button, film ? .play : nil) }.buttonStyle(MainButton()) }
        case .state(let st, let next):
            if let next, let button = st.button { Beside { Button { ways.go(.step(chat: desk.chat, step: next)) } label: { Half(button) }.buttonStyle(MainButton()) } }
        case .older(let back): Beside { Button { desk.show(desk.step?.round) } label: { Half(back) }.buttonStyle(GlassButton()) }
        case .look: OnlyLook()
        case .moment: EmptyView()
        }
    }

    // ---------- the answer ----------

    /// What the buttons are about. The pictures of a draft may change while it stays the same one
    private struct InFront: Equatable { let version: String?, subject: StepDesk.Subject }

    @ViewBuilder private var answer: some View {
        let k = desk.notes.list.count, saying = desk.saying, speaks = desk.takesVoice, under = text.isAccessibilitySize
        // Several web pages are chosen between on the computer: from here the agent gets words
        let approves = (desk.review?.pages.count ?? 0) < 2, inFront = InFront(version: desk.front?.version, subject: desk.subject)
        HStack(spacing: 0) {
            Beside(under: under) {
                Button { desk.begin() } label: { Half(desk.step?.ask == "answer" ? W.answer : W.writeNote) }.buttonStyle(GlassButton()).givesWay(to: saying)
                if speaks, !under { SayButton(saying, .foot) }
                Group {
                    if k > 0 { Button { desk.press(sends) } label: { Half(W.sendNotes(k)) }.buttonStyle(MainButton()).onceRead(inFront) } else if desk.chooses {
                        Button { unlessSaid { desk.choose($0); leaves() } } label: { Half(W.thisOne) }.buttonStyle(MainButton()).onceRead(inFront)
                    } else if approves { Button { unlessSaid(approve) } label: { Half(W.approve) }.buttonStyle(MainButton()).onceRead(inFront) }
                }
                .givesWay(to: saying)
            }
            if speaks, under { SayButton(saying, .foot).padding(.trailing, Space.float) }
        }
        .disabled(desk.sending || saying.holdsBack)
        .saysOver(saying, hold: desk.saysHow)
    }

    /// What was said a moment ago may have no words yet. Once it has, it is a note, and that is sent instead
    private func unlessSaid(_ act: @escaping (StepDesk.Pressed) -> Void) { desk.press { if desk.notes.list.isEmpty { act($0) } } }

    private func sends(_ its: StepDesk.Pressed) {
        if desk.review != nil { return answers(false, its) }
        desk.send(its)
        leaves()
    }
    private func approve(_ its: StepDesk.Pressed) {
        if desk.review != nil { return answers(true, its) }
        Task { if await desk.approve(its, went: leaves) { say(W.approvedSoon) } }
    }
    private func answers(_ approved: Bool, _ pressed: StepDesk.Pressed) {
        let its = desk.its
        Task {
            guard await desk.answer(approved, pressed) else { return }
            say(!its.live ? W.reviewKept(its.called) : approved ? W.approvedSoon : W.answeredSoon)
            leaves()
        }
    }
}

private func say(_ words: String) { AccessibilityNotification.Announcement(words).post() }

/// The buttons beside each other, each half as wide as there is room, or `under` each other where the letters are large
private struct Beside<Buttons: View>: View {
    var under = false
    @ViewBuilder let buttons: Buttons
    var body: some View {
        let all = under ? AnyLayout(VStackLayout(spacing: Space.card)) : AnyLayout(HStackLayout(spacing: Space.card))
        all { buttons.barLetters() }.padding(.horizontal, Space.float)
    }
}
/// A button's words, as wide and as high as these are
private struct Half: View {
    let words: String
    let icon: AppIcon.Name?
    init(_ words: String, _ icon: AppIcon.Name? = nil) { (self.words, self.icon) = (words, icon) }
    var body: some View { Named(words, icon).frame(maxWidth: .infinity, minHeight: 32).padding(.horizontal, -Space.float) }
}

/// The field for a note, with the second or the picture it is about. What is typed is on the phone from the first letter.
private struct NoteBox: View {
    let desk: StepDesk
    @FocusState private var writes: Bool
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        if let note = desk.notes.writing {
            // The largest letters need the whole line, and what they are about has to stay in sight over the keyboard
            let old = note.old == true, large = text.isAccessibilitySize
            let at = desk.where(note).map { Text($0).type(.strong).monospacedDigit().foregroundStyle(.youInk).fixedSize() }
            VStack(alignment: .leading, spacing: 6) {
                if large { at.barLetters().padding(.horizontal, 4) }
                HStack(alignment: .bottom, spacing: 10) {
                    if !large { at.padding(.vertical, 10) }
                    MessageField(note.at == nil && note.place == nil ? W.noteWhole : W.noteHere, text: Binding { note.words } set: { desk.type($0) }, lines: large ? 1...2 : 1...5, label: W.noteHere).focused($writes).padding(.vertical, 2)
                    Button(action: keep) { FixedIcon(old ? .check : .up) }.buttonStyle(SendButton())
                        .disabled(note.words.allSatisfy(\.isWhitespace)).keyboardShortcut(.return, modifiers: .command).accessibilityLabel(old ? W.save : W.addNote)
                }
                .padding(.leading, 18).padding([.trailing, .vertical], 4).frame(minHeight: 52).washed(in: .rect(cornerRadius: Radius.box, style: .continuous))
                HStack(spacing: Space.edge) {
                    Button(W.cancel) { desk.close(drop: true) }
                    Spacer(minLength: 0)
                    if old { Button(W.remove) { remove(note) }.onceRead(note.id) }
                }
                .buttonStyle(LinkButton()).padding(.horizontal, 4).dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            .padding(.horizontal, Space.float).padding(.top, 14)
            .background(.paper, in: Leaf(radius: Radius.button))
            .onAppear { writes = true }
            // A tap on the picture says where, and the writing goes on
            .onChange(of: note.place) { writes = true }
        }
    }

    private func keep() {
        desk.keepNote()
        say(W.yourNotes)
    }
    private func remove(_ note: Note) {
        desk.close(drop: true)
        desk.remove(note.id)
    }
}
