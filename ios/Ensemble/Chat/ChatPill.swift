import SwiftUI

/// What stands now, over the message box: whose work it is and how far, the step, and the one button when something is to be done. A press beside the
/// button shows every step. While a question stands in the chat there is no pill, since that is the one thing to do; and while the computer is away it
/// says so, unless the person can go on without it.
struct ChatPill: View {
    let topic: ChatTopic
    /// Says to the agent what a button stands for
    let tell: (String) -> Void
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var steps = false

    private enum Over {
        case away, post(InboxItem), work(Status)
        var kind: Int { switch self { case .away: 0; case .post: 1; case .work: 2 } }
    }
    /// `its`: what it takes back or says. Nothing when it only shows something
    private struct Act { let words: String, main: Bool, its: String?, does: () -> Void }

    var body: some View {
        let over = over
        VStack(spacing: 0) {
            Group {
                switch over {
                case .away?: AwayPill()
                case .post(let post)?: PostPill(post: post).id(post.id)
                case .work(let st)?: work(st)
                case nil: EmptyView()
                }
            }
            .padding(.top, 8).transition(.floats(still: still))
        }
        .padding(.horizontal, Space.float).frame(maxWidth: Size.column).animation(still ? .ease : .settle, value: over?.kind)
        .sheet(isPresented: $steps) { list }
    }

    // ---------- what it says ----------

    private var over: Over? {
        let its = phone.whose(topic.id), sent = phone.outbox.done(topic.id), asked = topic.question != nil
        if let lasts = Strip.says(phone, its)?.title {
            guard !asked, its.state != .newer, its.state != .older, var st = now(sent), st.kind == .step || sent != nil else { return .away }
            if sent == nil { st.line = lasts }
            return .work(st)
        }
        let posts = phone.inbox.filter { $0.kind == .post && $0.chat == topic.id }
        if let post = posts.first(where: { $0.stands == .goes }) ?? posts.first { return .post(post) }
        guard !asked, var st = now(sent) else { return nil }
        if st.tone == .work, sent == nil {
            // What it does now, else where the person comes in next. Without a workflow that is said already
            let doing = topic.workflow == nil ? nil : topic.chat?.doing, next = st.next.flatMap { $0.isEmpty || $0 == st.step?.label ? nil : W.thenYou($0) }
            st.line = phone.outbox.stops(topic.id) ? W.stopping : doing.flatMap { $0.isEmpty ? nil : $0 } ?? next ?? ""
        }
        return .work(st)
    }

    private func now(_ sent: Sent?) -> Status? {
        guard let chat = topic.chat else { return nil }
        let own = status(topic.workflow, topic.turn, sent)
        // A plan to read or a card isn't a step: what it is the Inbox knows
        if chat.state == .waiting, topic.question == nil, own?.waits == nil {
            return phone.inbox.first { $0.chat == topic.id && ($0.kind == .plan || $0.kind == .card) }?.status ?? Status(tone: .turn, title: W.yourTurn)
        }
        if let own { return own }
        guard var st = chat.stands else { return nil }
        if chat.state == .stopped || chat.state == .paused {
            st.line = chat.why ?? ""
            (st.button, st.says) = chat.state == .stopped ? (W.fix, W.stoppedSays) : (W.carryOn, W.continueSays)
        }
        return st
    }

    // ---------- how it stands there ----------

    @ViewBuilder private func work(_ st: Status) -> some View {
        let ring = AgentRing(topic.chat?.agent ?? "", st.tone, share: topic.workflow?.share)
        let open: (() -> Void)? = topic.workflow?.steps.isEmpty == false ? { steps = true } : nil
        if let act = act(st) {
            NowCard(st, open: open) { ring } acts: {
                Group { if act.main { Button(act.words, action: act.does).buttonStyle(MainButton(low: true)) } else { Button(act.words, action: act.does).buttonStyle(TintedButton(low: true)) } }
                    .onceRead(act.its)
            }
        } else { NowCard(st, open: open) { ring } }
    }

    private func act(_ st: Status) -> Act? {
        if let sent = phone.outbox.done(topic.id) {
            guard sent.kept, let entry = sent.entry, entry.went != true else { return nil } // once it was sent it may have arrived
            return Act(words: W.takeBack, main: false, its: entry.id) {
                if entry.list != nil { phone.notes.takeBack(entry) }
                phone.outbox.drop(entry.id)
            }
        }
        guard let button = st.button else { return nil }
        // Also a phone that may only look can look
        if st.kind == .step, let step = st.waits { return Act(words: button, main: true, its: nil) { ways.go(.step(chat: topic.id, step: step.id)) } }
        // Once: it is gone until the computer has heard it
        guard let says = st.says, phone.account.may, !phone.outbox.of(topic.id).contains(where: { $0.with["pressed"]?.bool == true && $0.error == nil }) else { return nil }
        return Act(words: button, main: true, its: says) { tell(says) }
    }

    @ViewBuilder private var list: some View {
        if let flow = topic.workflow, let st = status(flow, topic.turn, phone.outbox.done(topic.id)) {
            StepList(title: flow.project.isEmpty || flow.project == topic.chat?.title ? W.allSteps : flow.project, chat: topic.id, flow: flow, status: st) { step in
                steps = false
                ways.go(.step(chat: topic.id, step: step))
            }
        }
    }
}

/// A post of this chat's: one that goes out by itself is stopped here
private struct PostPill: View {
    let post: InboxItem
    @Environment(Phone.self) private var phone
    @State private var stopping = false
    /// Why it didn't stop
    @State private var trouble: String?

    var body: some View {
        let goes = post.stands == .goes
        GoesOn(post.status.title, trouble ?? (goes ? "" : post.status.line), in: trouble == nil ? .ink2 : .fail, lines: 3) {
            FixedIcon(.share).foregroundStyle(.ink3).frame(width: Size.ring, height: Size.ring)
        } tail: {
            if goes, phone.account.may { Button(stopping ? W.stopping : W.stop, action: stop).buttonStyle(TintedButton(low: true)).disabled(stopping).onceRead(post.id) }
        }
        .sensoryFeedback(.error, trigger: trouble) { $1 != nil }
    }

    private func stop() {
        (stopping, trouble) = (true, nil)
        Task {
            do { try await phone.ask("publish.cancel", ["post": .string(post.post ?? "")]) } catch {
                let why = error as? Refused
                trouble = why?.code == "away" || why?.code == "lost" ? W.stopNeeds(phone.whose(post.id).called) : why.flatMap { $0.words.isEmpty ? nil : $0.words } ?? W.failed
                stopping = false
            }
        }
    }
}
