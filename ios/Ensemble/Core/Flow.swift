import Foundation

// Where a workflow is, worked out from its steps and the chat's state: the app's table (workflow-status-design.md §2), with the app's
// one rule for whose turn it is (crates/agent-api/src/workflow/turn.rs). As phone/flow.js.

/// What a chat or a step shows. `chip`: what the app's window says for this chat, unless this phone has sent something since.
nonisolated struct Status: Hashable, Sendable {
    nonisolated enum Tone: String, Sendable { case turn, work, stop, over, bad }
    nonisolated enum Kind: String, Sendable { case step, question, plan }

    var flow: Flow?
    /// The workflow's own steps in a row, and those of them that are in work, wait for the person, and come to them next
    var steps: [Step] = []
    var now: Step?
    var waits: Step?
    var yours: Step?
    var chip: Chip?

    var tone: Tone
    var kind: Kind?
    var permission = false
    var paused = false
    var quiet = false
    /// The step that the title is about
    var step: Step?
    var title = ""
    var line = ""
    var button: String?
    /// What the button says to the agent
    var says: String?
    /// Where the person comes in next, while the agent works
    var next: String?
}

/// How it is with a chat, as `status` takes it. `said`: when the person last wrote.
nonisolated struct Turn: Hashable, Sendable {
    var state: Chat.State?
    var since: String?
    var why: String?
    var question: Asks?
    var said: Date?

    nonisolated struct Asks: Hashable, Sendable {
        var words = ""
        var permission = false
    }

    init(state: Chat.State? = nil, since: String? = nil, why: String? = nil, question: Asks? = nil, said: Date? = nil) {
        (self.state, self.since, self.why, self.question, self.said) = (state, since, why, question, said)
    }

    /// In a list the computer has decided whose turn it is: a chat with something for the person is `waiting`, so in one that is `working` nothing is.
    init(listed c: Chat, question: Asks? = nil) {
        self.init(state: c.state, since: c.since, why: c.why, question: question, said: c.state == .working ? .distantFuture : nil)
    }
}

/// What this phone has just sent for a step, or has `kept` until its computer is back (`called`)
nonisolated struct Sent: Hashable, Sendable {
    nonisolated enum Did: Sendable { case approved, chose, notes }

    var did: Did
    var notes: Int?
    var kept = false
    var called = ""
    var entry: Entry?
}

nonisolated extension Step {
    var isFilm: Bool { Kinds.isFilm(show, view: view) }
    var isText: Bool { Kinds.isText(show, view: view) }

    var round: Round? { rounds.last }

    /// Nothing is left in it: it is over, or the person has approved it and the file will say so
    var over: Bool { status == .done || status == .skipped || (status == .waiting && round?.you?.did == "approved") }

    /// An agent marks a step late, so what the person has sent counts before the file does.
    func isYours(_ chat: Turn = Turn()) -> Bool {
        guard status == .waiting else { return false }
        let busy = chat.state == .working
        guard let you = round?.you else {
            guard busy, let at = date(round?.at), let said = chat.said else { return true }
            return said <= at
        }
        return you.did != "approved" && you.did != "notes" && !busy
    }

    /// "Draft 2": the number in the file's name, else how many times it came to the person
    func draft(_ r: Round? = nil) -> (k: Int, words: String) {
        let shown = (r ?? round)?.show.flatMap { $0.isEmpty ? nil : $0 } ?? show ?? ""
        let k = Kinds.draft(shown) ?? max(1, r.map { r in (rounds.firstIndex(of: r) ?? -1) + 1 } ?? rounds.count)
        return (k, W.draft(k, Kinds.isFilm(shown, view: view)))
    }

    /// What the person gets to see: the draft, or the step when there is only one version of it
    var whatWaits: String { isFilm || rounds.count > 1 ? draft().words : label }

    /// One button for anything to see, film or text
    var verb: String {
        switch ask {
        case "choose": W.choose
        case "answer": W.answer
        default: view?.isEmpty == false || show?.isEmpty == false ? W.look : W.open
        }
    }

    /// The draft an answer is for. The computer refuses it when there is a newer one.
    func version(_ r: Round? = nil) -> String? { (r ?? round).map(\.version) ?? show }
}

nonisolated extension [Step] {
    /// Steps inside parts count as the work's own steps; a step that has a status of its own holds its items.
    var flat: [Step] { flatMap { !$0.steps.isEmpty && $0.status == .none ? $0.steps.flat : [$0] } }
}

/// What a file is, by its name. A name may have a place in it behind `#`.
nonisolated enum Kinds {
    static func isFilm(_ path: String?, view: String? = nil) -> Bool { view == "video" || ends(path, ["mp4", "mov", "webm", "m4v"]) }
    static func isText(_ path: String?, view: String? = nil) -> Bool { view == "document" || ends(path, ["md", "mdx", "txt"]) }
    static func isPicture(_ path: String?) -> Bool { ends(path, ["png", "jpg", "jpeg", "webp", "gif", "svg", "avif"]) }

    private static func ends(_ path: String?, _ kinds: [String]) -> Bool {
        guard let path = path?.lowercased() else { return false }
        return kinds.contains { path.hasSuffix(".\($0)") || path.contains(".\($0)#") }
    }

    private static let named = try! NSRegularExpression(pattern: #"-v0*([0-9]+)\.[a-z0-9]+(#|\z)"#, options: .caseInsensitive)

    /// The number in `film-v002.mp4`
    static func draft(_ path: String) -> Int? {
        guard path.contains("-v") || path.contains("-V"), let m = named.firstMatch(in: path, range: NSRange(path.startIndex..., in: path)) else { return nil }
        return Range(m.range(at: 1), in: path).flatMap { Int(path[$0]) }
    }
}

nonisolated func status(_ flow: Flow?, _ chat: Turn = Turn(), _ sent: Sent? = nil, at present: Date = .now) -> Status? {
    guard let flow, !flow.steps.isEmpty || flow.bad?.isEmpty == false else { return nil }
    let steps = flow.steps.flat
    let waitsAt = steps.firstIndex { $0.isYours(chat) }
    let nowAt = steps.firstIndex { $0.status == .doing } ?? steps.indices.first { steps[$0].status == .waiting && $0 != waitsAt && !steps[$0].over }
    let nextAt = steps.indices.first { !steps[$0].over && $0 != nowAt && $0 != waitsAt }
    let left = steps.indices.filter { !steps[$0].over }
    let yoursAt = left.first { $0 != waitsAt && (steps[$0].ask?.isEmpty == false || steps[$0].by == "person") }
    nonisolated func step(_ i: Int?) -> Step? { i.map { steps[$0] } }
    let (now, waits, next) = (step(nowAt), step(waitsAt), step(nextAt))

    var base = Status(flow: flow, steps: steps, now: now, waits: waits, yours: step(yoursAt), tone: .work)
    if sent == nil, let tone = flow.tone, let word = flow.word, !word.isEmpty { base.chip = Chip(tone: tone, word: word) }
    nonisolated func give(_ tone: Status.Tone, _ change: (inout Status) -> Void) -> Status {
        var st = base
        st.tone = tone
        change(&st)
        return st
    }

    // The workflow's file can't be read: the steps, if any, are those from before (moment.rs, row Bad)
    if flow.bad?.isEmpty == false {
        let before = !steps.isEmpty && flow.written?.isEmpty == false
        return give(.bad) { $0.title = before ? W.stepsFrom(W.clockOf(flow.written)) : W.badSteps; $0.line = before ? W.badSince : W.badFromStart; $0.button = W.fix; $0.says = W.fixSays }
    }
    if let q = chat.question {
        return give(.turn) { $0.kind = .question; $0.permission = q.permission; $0.step = waits ?? now; $0.title = q.permission ? W.permission : W.question; $0.line = q.words; $0.button = W.answer }
    }
    if let waits, let sent, sent.kept {
        return give(.work) {
            $0.chip = Chip(tone: .held, word: "")
            $0.step = waits
            $0.title = sent.did == .approved ? W.keptApproval : sent.did == .chose ? W.keptChoice : W.keptNotes(sent.notes ?? 0)
            $0.line = W.waitsToSend(sent.called)
        }
    }
    if let waits, let sent {
        return give(.work) { $0.step = waits; $0.title = sent.did == .approved ? W.approvedSoon : (sent.notes ?? 0) > 0 ? W.notesSoon(sent.notes!) : W.answeredSoon }
    }
    if let waits {
        let look = waits.round?.look ?? ""
        return give(.turn) {
            $0.kind = .step
            $0.step = waits
            $0.title = W.ready(waits.whatWaits)
            $0.line = !look.isEmpty ? look : waits.ask == "choose" ? W.pickOne : W.approveOrNotes
            $0.button = waits.verb
        }
    }
    // No count of drafts on the card (moment.rs, `finished`): it stands beside the step in the list of steps
    if left.isEmpty { return give(.over) { $0.title = W.isFinished(flow.project); $0.line = W.everyStepDone } }
    let at = now ?? next
    let why = chat.why ?? ""
    // It broke off, and is handed to the agent to be fixed; or nobody is at it: the person pressed Stop, or the computer's app was closed (`why`),
    // and it goes on when they say so. Where the work is, or comes next (moment.rs, row Stopped)
    if chat.state == .stopped, let at {
        return give(.stop) { $0.step = at; $0.title = W.stoppedDuring(at.label); $0.line = why; $0.button = W.fix; $0.says = W.stoppedSays }
    }
    if chat.state == .paused, let at {
        return give(.stop) { $0.paused = true; $0.step = at; $0.title = W.pausedDuring(at.label); $0.line = !why.isEmpty ? why : W.youPaused(W.ago(chat.since, now: present)); $0.button = W.carryOn; $0.says = W.continueSays }
    }
    if chat.state != .working, let now {
        return give(.stop) { $0.quiet = true; $0.step = now; $0.title = W.notFinished(now.label); $0.line = W.endedTurn; $0.button = W.carryOn; $0.says = W.continueSays }
    }
    if chat.state != .working, let next {
        return give(.stop) { $0.quiet = true; $0.step = next; $0.title = W.comesNext(next.label); $0.line = W.waitsForGo; $0.button = W.carryOn; $0.says = W.goSays }
    }
    guard let at, let index = nowAt ?? nextAt else { return base }
    let items = at.status != .none ? at.steps : []
    let ownAt = at.ask?.isEmpty == false ? index : yoursAt
    return give(.work) {
        $0.step = at
        if let you = at.round?.you, you.did == "notes" { $0.title = W.workingOn(you.notes ?? 0) }
        else { $0.title = items.isEmpty ? at.label : "\(at.label), \(W.ofMany(items.count { $0.over }, items.count))" }
        $0.line = W.agentAtWork(W.minutes(present.timeIntervalSince(date(chat.since) ?? present)))
        if let own = step(ownAt) { $0.next = own.rounds.isEmpty ? own.label : W.draft(ownAt == index ? own.draft().k + 1 : 1, own.isFilm) }
    }
}

nonisolated extension Flow {
    /// How far the work is, 0 to 1: every step counts the same, and one in work by how many of its items are done
    var share: Double? {
        let all = steps.flat
        if all.isEmpty { return nil }
        let each = all.map { step -> Double in step.over ? 1 : step.steps.isEmpty ? 0 : Double(step.steps.count(where: \.over)) / Double(step.steps.count) }
        return each.reduce(0, +) / Double(all.count)
    }
}

nonisolated extension Chat {
    /// Where it stands, for its row in a list, the ring round its agent and the pill: in `title`, what is done or what it waits for. Nothing when nothing
    /// goes on in it.
    var stands: Status? {
        if state == .working, let doing, !doing.isEmpty { return Status(tone: .work, title: doing) }
        let turn = Turn(listed: self)
        // Something waits that is no step: a question or a permission (`asks`), else a plan
        let waits = state == .waiting && !(workflow?.steps.flat.contains { $0.isYours(turn) } ?? false)
        if waits, asks == nil { return Status(tone: .turn, title: W.yourTurn) }
        if let its = status(workflow, Turn(listed: self, question: waits ? asks.map { Turn.Asks(permission: $0 == .permission) } : nil)) { return its }
        switch state {
        case .waiting: return Status(tone: .turn, title: asks == .permission ? W.permission : W.question)
        case .working: return Status(tone: .work, title: W.working)
        case .stopped: return Status(tone: .bad, title: W.stopped)
        case .paused: return Status(tone: .stop, title: W.paused)
        case .idle: return nil
        }
    }
}
