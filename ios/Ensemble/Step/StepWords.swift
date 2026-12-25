import SwiftUI

/// What stands on the paper: which draft it is, what is asked or how it stands, a text itself, the person's notes, and what they said the time before
struct StepWords: View {
    let desk: StepDesk
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var letters
    /// The one a document begins with that an agent asks about; before it is read, and without one, its file's name
    @State private var title: String?

    var body: some View {
        let lines = says
        VStack(alignment: .leading, spacing: 8) {
            if let news = desk.said { back(news).transition(.opacity) }
            if desk.step != nil { name }
            VStack(alignment: .leading, spacing: 8) {
                if desk.review != nil { There(desk.id) }
                ForEach(lines.indices, id: \.self) { Text(lines[$0].words).type(.body).foregroundStyle(lines[$0].colour) }
                if let problem = desk.problem { Text(problem).type(.body).foregroundStyle(.fail) }
                if !shown { Text(W.notHere(desk.its.called)).type(.body).foregroundStyle(.ink2) }
            }
            .padding(.horizontal, Space.edge)
            if letters.isAccessibilitySize { AwayPill().padding(.horizontal, Space.float) }
            if case .text(let path) = desk.subject { text(path) } else if desk.isLatest || desk.came {
                VStack(alignment: .leading, spacing: 0) { ForEach(desk.notes.list) { note in NoteRow(desk: desk, note: note) { opens(note) }.lands(note.id == desk.saying.landed).transition(.opacity) } }.padding(.horizontal, Space.edge)
            }
            if let before = desk.before { said(before) }
            if let review = desk.review { Besides(desk: desk, review: review) }
        }
        .padding(.top, 22).padding(.bottom, Space.float).frame(maxWidth: .infinity, alignment: .leading)
        .animation(still ? nil : .settle, value: desk.said).animation(still ? nil : .settle, value: desk.notes.list.map(\.id))
    }

    // ---------- which one it is ----------

    @ViewBuilder private var name: some View {
        if desk.drafts.isEmpty {
            Heading(title ?? desk.name(), .title).frame(minHeight: (desk.step?.rounds.count ?? 0) > 1 ? Size.touch : 0).padding(.horizontal, Space.edge)
        } else {
            // The newest first, and as large as a name alone, since that is what they are
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    ForEach(desk.drafts.reversed(), id: \.self) { round in
                        let front = round == desk.front
                        Button { desk.show(round) } label: { Text(desk.name(round)).type(.title).foregroundStyle(front ? Color.ink : .ink3).fixedSize().frame(minWidth: Size.touch, minHeight: Size.touch, alignment: .leading).contentShape(.rect) }
                            .buttonStyle(CardButton()).accessibilityAddTraits(front ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Space.edge)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal).sensoryFeedback(.selection, trigger: desk.front)
        }
    }

    // ---------- what is asked, or how it stands ----------

    private struct Says { let words: String, colour: Color }

    private var says: [Says] {
        if desk.gone { return [Says(words: W.reviewGone, colour: .ink2)] }
        guard let foot = desk.foot else { return [] }
        let asked: [Says] = switch foot {
        case .answer(let st): [Says(words: st.line, colour: .ink)]
        case .look: [Says(words: desk.front?.look ?? "", colour: .ink)]
        case .kept(let title, let line, _), .newer(let title, let line, _, _): [Says(words: sentences(title, line), colour: .ink)]
        case .moment: [Says(words: W.oneMoment, colour: .ink2)]
        case .older: answered
        case .state(let st, let next): answered + how(st, elsewhere: next != nil)
        }
        return (asked + (desk.review?.evidence.map { Says(words: $0, colour: .ink2) } ?? [])).filter { !$0.words.isEmpty }
    }
    /// What the person said about the draft in front, or that nobody asked them
    private var answered: [Says] {
        if let alone = desk.alone { return [Says(words: alone, colour: .ink2)] }
        guard let you = desk.front?.you else { return [] }
        return switch you.did {
        case "approved": [Says(words: W.youApproved, colour: .done)]
        case "notes": [Says(words: W.youSent(max(1, you.notes ?? 1)), colour: .ink2)]
        default: [Says(words: W.answered, colour: .ink2)]
        }
    }
    /// How the workflow stands, as far as it is about this step, or about another one that waits
    private func how(_ st: Status, elsewhere: Bool) -> [Says] {
        guard let step = desk.step else { return [] }
        let said = !answered.isEmpty
        if elsewhere || st.step?.id == step.id || !step.over { return said && !elsewhere && st.tone == .work ? [] : [Says(words: sentences(st.title, st.line), colour: st.tone.ink)] }
        return said ? [] : [Says(words: W.stepDone, colour: .done)]
    }

    /// Whether what belongs to the draft can be shown, if anything does
    private var shown: Bool { desk.review != nil || desk.subject != .none || (Step.some(desk.front?.show) ?? Step.some(desk.step?.show)) == nil }

    /// What came back, and why
    private func back(_ news: StepDesk.News) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(news.title).type(.strong).foregroundStyle(.ink)
            Text(news.line).type(.body).foregroundStyle(.ink2)
            Button(W.gotIt, action: desk.gotIt).buttonStyle(LinkButton()).padding(.bottom, -8)
        }
        .padding(Space.inside).frame(maxWidth: .infinity, alignment: .leading).washed(in: .rect(cornerRadius: Radius.picture, style: .continuous))
        .padding(.horizontal, Space.float).padding(.bottom, 8).accessibilityElement(children: .contain)
    }

    // ---------- a text ----------

    private func text(_ path: String) -> some View {
        // Those on an earlier version stand before it: its lines are others by now
        let version = desk.step?.version(desk.front), notes = desk.isLatest || desk.came ? desk.notes.list : []
        let own = notes.filter { StepDesk.line($0.place) != nil && ($0.of?.isEmpty != false || $0.of == version) }, others = notes.filter { note in !own.contains { $0.id == note.id } }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(others) { note in NoteRow(desk: desk, note: note) { opens(note) }.padding(.horizontal, Space.edge) }
            TextPage(chat: desk.chat, path: path, notes: own, at: StepDesk.line(desk.notes.writing?.place), title: desk.review == nil ? nil : $title, came: { desk.shown(path, $0) }, onnote: opens, ontap: desk.takesNotes && desk.isLatest ? { line, quote in desk.begin(place: "\(path)#L\(line)", quote: quote) } : nil)
                .id("\(path)|\(version ?? "")").padding(.top, Space.inside)
        }
    }

    // ---------- what was said ----------

    private func opens(_ note: Note) { if desk.takesNotes { desk.edit(note) } else { desk.look(at: note) } }

    private func said(_ before: StepDesk.Before) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title = before.title { Text(title).type(.small).foregroundStyle(.ink2) }
            Text("“\(before.first)”").type(.body).foregroundStyle(.ink)
            if before.more > 0 { Text(W.andMore(before.more)).type(.body).foregroundStyle(.ink2) }
        }
        .padding(.top, Space.inside).padding(.horizontal, Space.edge).accessibilityElement(children: .combine)
    }
}

/// A note that is written and not sent: where it is, and what it says. A tap shows the place and opens it.
private struct NoteRow: View {
    let desk: StepDesk
    let note: Note
    let act: () -> Void
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        // With the largest letters where it is stands over what it says
        let beside = text.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 14))
        Button(action: act) {
            beside {
                if let at = desk.where(note) { Text(at).type(.strong).monospacedDigit().foregroundStyle(.youInk).fixedSize() }
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: note.words).type(.body).foregroundStyle(.ink)
                    if desk.isOld(note), !desk.came, let draft = note.draft.flatMap(Step.some) { Text(W.from(draft)).type(.small).foregroundStyle(.ink2) }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 10).frame(minHeight: Size.touch).contentShape(.rect)
        }
        .buttonStyle(CardButton()).accessibilityElement(children: .combine)
    }
}

/// What an agent asks about besides what is in front: the films, pictures and pages under each other, then the names of what a phone can't show
private struct Besides: View {
    let desk: StepDesk
    let review: Review

    var body: some View {
        let all = review.besides, not = all.filter { !review.shows($0) }
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: Space.float) {
                ForEach(all.filter(review.shows), id: \.self) { ShownThing(shown: Shown(id: $0, show: $0, note: Reviewed.name($0)), chat: desk.chat) }
                if !not.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(not, id: \.self) { Text(verbatim: Reviewed.name($0)).type(.body).foregroundStyle(.ink) }
                        Text(W.reviewNotShown(desk.its.called)).type(.body).foregroundStyle(.ink2)
                    }
                }
            }
            .padding(.top, Space.inside).padding(.horizontal, Space.edge)
        }
    }
}
