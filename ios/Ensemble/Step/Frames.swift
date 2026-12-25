import Foundation

// What the reel, the line and the list of steps show, without drawing it (phone/steps.js; the app's rules are in
// crates/agg-view/src/steps/reel.rs and list.rs). What the steps mean is in Core/Flow.swift.

/// One frame of a step: a piece that is made or to come, or the person's own part (`gate` before it, `yours` while it waits, `passed` after)
nonisolated enum FrameKind: String, Sendable {
    // The one that says most about where the work is comes first: the person's turn, what broke off or is being made, then what is to
    // come (the person's first), then what is done (the person's first, so it stays marked)
    case yours, broke, now, held, unsure, gate, later, skipped, passed, made

    static let rank: [FrameKind] = [.yours, .broke, .now, .held, .unsure, .gate, .later, .skipped, .passed, .made]
    /// The one kind that stands for a run of frames
    static func one(of kinds: [FrameKind]) -> FrameKind { rank.first { kinds.contains($0) } ?? .made }
}

/// What the person does at a step where they come in: approve, choose, answer, review, `do` (all of it is theirs), `stop` (the agent stopped
/// there for them without saying how)
nonisolated enum Human: String, Sendable { case approve, choose, answer, review, `do`, stop }

/// Whose turn it is, and its word. Tones: yours (the only filled one), agent, broke, held, unsure (dashed), over, fresh (not begun).
nonisolated struct Chip: Hashable, Sendable {
    var tone: Tone
    var word: String

    /// The app sends the chip its window has for the chat (`status.chip`, the workflow's `tone` and `word`), and that is what is drawn; what
    /// follows is the same rule (moment.rs, `chip`) for what this phone has just sent and the app hasn't taken in yet.
    static func of(_ status: Status) -> Chip? {
        if let chip = status.chip { return chip }
        // One word a state, the window's (moment.rs `chip`, words.rs)
        if status.tone == .bad { return Chip(tone: .unsure, word: W.fileError) }
        // A question or a permission in a chat without a workflow: the composer's word for the turn (words.rs `ALLOW`, `ANSWER`)
        if status.kind == .question, status.flow == nil { return Chip(tone: .yours, word: status.permission ? W.allow : W.answer) }
        if status.tone == .turn { return Chip(tone: .yours, word: W.yourTurn) }
        if status.tone == .work { return Chip(tone: .agent, word: W.working) }
        if status.tone == .over { return Chip(tone: .over, word: W.finished) }
        if status.paused { return Chip(tone: .held, word: W.paused) }
        if !status.quiet { return Chip(tone: .broke, word: W.stopped) }
        // The agent ended its turn with the work unfinished, or before the next step: it waits for the person's Continue (moment.rs rows Left
        // and Next). When nothing was ever done, nothing was begun.
        let begun = status.now != nil || status.steps.contains { $0.status != .skipped && $0.over }
        return begun ? Chip(tone: .yours, word: W.yourTurn) : Chip(tone: .fresh, word: W.notBegun)
    }

    /// Without a workflow, from the chat's state alone; nothing when nothing goes on
    static func of(_ chat: Chat) -> Chip? {
        switch chat.state {
        case .waiting: Chip(tone: .yours, word: chat.asks == .permission ? W.allow : chat.asks == .question ? W.answer : W.yourTurn)
        case .working: Chip(tone: .agent, word: W.working)
        case .stopped: Chip(tone: .broke, word: W.stopped)
        case .paused: Chip(tone: .held, word: W.paused)
        case .idle: nil
        }
    }
}

nonisolated extension Step {
    /// Only a name over other steps
    var isPart: Bool { !steps.isEmpty && status == .none }
    /// The pieces it makes: fourteen clips
    var pieces: [Step] { isPart ? [] : steps }
    /// What it shows: the newest it made, else the first of its pieces that shows something
    var shows: String? { Self.some(show) ?? rounds.last { Self.some($0.show) != nil }?.show ?? pieces.lazy.compactMap { Self.some($0.show) }.first }
    /// Nothing where the person doesn't come in
    var human: Human? {
        if isPart { return nil }
        if by == "person" { return .do }
        if let ask = Self.some(ask) { return ["approve", "choose", "answer", "review"].contains(ask) ? Human(rawValue: ask) : .approve }
        return status == .waiting || !rounds.isEmpty ? .stop : nil
    }
    /// Its last draft went on without them, and what the agent said about that
    var passed: Passed? { round?.you == nil ? round?.passed : nil }
    /// The person's step that shows nothing: its icon stands for it
    var isIconic: Bool { human != nil && shows == nil }
    /// What the person's mark says: "You approve it", "3 questions for you", "You weren't asked"
    var humanWords: String {
        if let passed { return W.notAsked(passed.why) }
        guard let human else { return "" }
        return human == .answer ? W.questionsFor(questions) : W.human[human.rawValue] ?? ""
    }

    static func some(_ words: String?) -> String? { words?.isEmpty == false ? words : nil }
}

/// Where a step is
nonisolated enum Stands: Sendable { case yours, works, stopped, rests, skipped, done, todo }

/// A step, or a run of them, as the reel shows it
nonisolated struct ReelItem: Equatable, Sendable, Identifiable {
    var id: String
    var step: Step?
    var label: String
    var count = ""
    var kinds: [FrameKind]
    var you: FrameKind?
    var pictures: [String?] = []
    var stands: Stands?
    var at = false
    var blocks: [FrameKind] = []

    /// Every frame of it, the person's last
    var withYou: [FrameKind] { kinds + (you.map { [$0] } ?? []) }

    /// At most `MOST` frames, ending one after the first that isn't made
    var span: Range<Int> {
        let end = kinds.firstIndex { $0 != .made }.map { min($0 + 2, kinds.count) } ?? kinds.count
        return max(0, end - Frames.most)..<max(end, min(Frames.most, kinds.count))
    }
    /// The one of `span` that is larger: what waits for the person, else the first that isn't made
    var big: Int? {
        guard at else { return nil }
        return you == .yours ? span.last { kinds[$0] == .made } : span.first { kinds[$0] != .made }
    }
}

/// A step in the line
nonisolated struct LineSection: Equatable, Sendable {
    enum State: String, Sendable { case done, now, yours, stopped, held, skipped, todo }

    var state: State
    var bead: Bool
    var at = false
    /// The first step of a part, which leaves a gap before it
    var starts = false
    /// How far it is, in hundredths
    var part = 50
    var again = false

    init(_ kind: FrameKind, you: FrameKind? = nil) {
        state = switch kind {
        case .made, .passed: .done
        case .now: .now
        case .yours: .yours
        case .broke: .stopped
        case .held: .held
        case .skipped: .skipped
        case .unsure, .gate, .later: .todo
        }
        bead = (you != nil || [.gate, .yours, .passed].contains(kind)) && kind != .skipped
    }
}

/// A row in the list of every step
nonisolated struct StepLine: Equatable, Sendable, Identifiable {
    var id: String { step.id }
    var step: Step
    var kind: FrameKind
    var at: Bool
    var picture: String?
    /// The person's part, after the name, while the agent's part stands for the step
    var mark: FrameKind?
    /// In the frame itself
    var inFrame: Bool
    var says: String
    var opens: Bool { !step.rounds.isEmpty }
}

nonisolated struct Frames: Sendable {
    /// The phone has less room than the window: a step shows at most this many frames, and above `fold` steps the reel folds those made and
    /// those to come (the window: 8 and 6).
    static let most = 3
    static let fold = 5

    let flow: Flow
    let status: Status
    let chip: Chip?
    /// The step the status is about: where the work is, or comes next
    let here: Step?

    init(_ flow: Flow, _ status: Status) {
        self.flow = flow
        self.status = status
        chip = Chip.of(status)
        here = status.tone == .over ? nil : status.step ?? flow.steps.flat.first { !$0.over }
    }

    // From whose turn it is for the step the status is about, else from the file
    private func stands(_ s: Step) -> Stands {
        if s.id == here?.id, let chip {
            switch chip.tone {
            case .yours: return .yours
            case .agent: return .works
            case .broke: return .stopped
            case .held, .fresh: return status.now?.id == s.id ? .rests : .todo
            case .unsure, .over: break
            }
        }
        if s.status == .skipped { return .skipped }
        if s.over { return .done }
        if s.status == .waiting, s.round?.you == nil, !s.isPart { return .yours }
        if s.status == .doing, chip?.tone == .agent { return .works }
        return s.status == .doing || s.status == .waiting ? .rests : .todo
    }

    // What the step is at now
    private func front(_ stands: Stands, at: Bool) -> FrameKind {
        if at, let chip {
            switch chip.tone {
            case .yours: return .yours
            case .agent: return .now
            case .broke: return .broke
            case .held: return .held
            case .unsure: return .unsure
            case .over, .fresh: break
            }
        }
        switch stands {
        case .works: return .now
        case .yours: return .yours
        case .stopped: return .broke
        case .rests: return .held
        case .done, .skipped: return .made
        case .todo: return .later
        }
    }

    // The frames of what the agent makes at a step, oldest first: its drafts or its pieces, the one it is at among them. Where the person comes
    // in, their turn is their own frame (`you`), so what was made for it stands made here.
    private func kinds(_ s: Step, _ stands: Stands, _ at: FrameKind) -> [FrameKind] {
        if s.by == "person" || stands == .skipped { return [] }
        let alone = s.isIconic
        if stands == .todo { return alone ? [] : [.later] }
        if alone, stands == .done || stands == .yours { return [] }
        let pieces = s.pieces
        if stands == .done { return Array(repeating: .made, count: max(s.rounds.count, pieces.count, 1)) }
        let apart = s.human != nil && at == .yours
        if alone { return apart ? [] : [at] }
        if !pieces.isEmpty {
            var out = pieces.map { $0.over ? FrameKind.made : .later }
            if apart { return out }
            if let first = out.firstIndex(of: .later) { out[first] = at } else { out.append(at) }
            return out
        }
        if !s.rounds.isEmpty {
            var out = s.rounds.map { _ in FrameKind.made }
            // The draft that waits is the newest; anything else makes one more.
            if apart { return out }
            if at == .yours { out[out.count - 1] = at } else { out.append(at) }
            return out
        }
        if apart { return s.shows == nil ? [] : [.made] }
        return [at]
    }

    // The person's own frame at a step where they come in: an empty outline before, their turn's colour while it is theirs, done after
    private func you(_ s: Step, _ stands: Stands, _ at: FrameKind) -> FrameKind? {
        if s.human == nil || stands == .skipped { return nil }
        if stands == .done { return .passed }
        return at == .unsure ? .unsure : at == .yours ? .yours : .gate
    }

    // What each frame shows, oldest first, as far as the message carries a picture of it: its drafts, else its pieces, else what it made
    private func pictures(_ s: Step) -> [String?] {
        if !s.rounds.isEmpty {
            return s.rounds.enumerated().map { i, r in
                Step.some(r.picture) ?? Self.still(r.show) ?? (i == s.rounds.count - 1 ? Step.some(s.picture) ?? Self.still(s.show) ?? s.pictures.first : nil)
            }
        }
        if !s.pieces.isEmpty { return s.pieces.map { p in Step.some(p.round?.picture) ?? Step.some(p.picture) ?? Self.still(p.show) ?? p.pictures.first } }
        return [Step.some(s.picture) ?? Self.still(s.show) ?? s.pictures.first]
    }

    // A path that is a picture itself, and none on the web
    private static func still(_ path: String?) -> String? {
        guard let path, Kinds.isPicture(path) || path.lowercased().contains(/\.bmp(#|$)/), !path.prefix(while: { $0 != ":" }).allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+.-".contains($0)) }) || !path.contains(":") else { return nil }
        return path
    }

    func entry(_ s: Step) -> ReelItem {
        let stands = stands(s)
        let at = s.id == here?.id
        let front = front(stands, at: at)
        let pieces = s.pieces
        return ReelItem(id: s.id, step: s, label: s.label, count: !pieces.isEmpty && stands != .done ? W.ofMany(pieces.count { $0.over }, pieces.count) : "",
                        kinds: kinds(s, stands, front), you: you(s, stands, front), pictures: pictures(s), stands: stands, at: at)
    }

    /// The steps as the reel shows them: a part opens where the work is in it, else it is its name, one frame and its blocks; more than `fold`
    /// fold those made and those to come around the one that is on.
    var reel: [ReelItem] {
        var out: [ReelItem] = []
        for e in flow.steps where e.status != .skipped {
            guard e.isPart else {
                out.append(entry(e))
                continue
            }
            let inside = e.steps.flat.filter { $0.status != .skipped }.map(entry)
            if inside.contains(where: \.at) {
                out += inside
            } else if !inside.isEmpty {
                let blocks = inside.map { FrameKind.one(of: $0.withYou) }
                out.append(ReelItem(id: e.id, label: e.label, kinds: [.one(of: blocks)], stands: inside.allSatisfy { $0.stands == .todo } ? .todo : nil, blocks: blocks))
            }
        }
        if out.count <= Self.fold { return out }
        let at = out.firstIndex(where: \.at) ?? out.firstIndex { $0.stands == .todo } ?? out.count - 1
        let from = max(0, at - 1)
        let to = min(at + 2, out.count)
        return Self.put(out[..<from], W.made, todo: false) + out[from..<to] + Self.put(out[to...], W.toCome, todo: true)
    }

    // A run of two or more steps as one, named `label`; one alone as it is
    private static func put(_ run: ArraySlice<ReelItem>, _ label: String, todo: Bool) -> [ReelItem] {
        if run.count < 2 { return Array(run) }
        let blocks = run.flatMap { $0.blocks.isEmpty ? [FrameKind.one(of: $0.withYou)] : $0.blocks }
        return [ReelItem(id: todo ? "to come" : "made", label: label, kinds: [(todo ? blocks.first : blocks.last) ?? .made], stands: todo ? .todo : nil, blocks: blocks)]
    }

    /// The whole workflow as one line, a section a step
    var line: [LineSection] {
        var out: [LineSection] = []
        for (n, e) in flow.steps.enumerated() {
            if !e.isPart { out.append(section(e, starts: false)) }
            else { for (k, s) in e.steps.flat.enumerated() { out.append(section(s, starts: n > 0 && k == 0)) } }
        }
        return out
    }
    private func section(_ s: Step, starts: Bool) -> LineSection {
        let i = entry(s)
        let pieces = s.pieces
        var out = LineSection(i.stands == .skipped ? .skipped : .one(of: i.withYou), you: i.you)
        out.at = i.at
        out.starts = starts
        if !pieces.isEmpty { out.part = min(96, max(8, pieces.count { $0.over } * 100 / pieces.count)) }
        out.again = !s.rounds.isEmpty
        return out
    }

    /// Every step in order, each with a frame of where it is and of what it made last
    var list: [StepLine] { flow.steps.flat.map(row) }
    private func row(_ s: Step) -> StepLine {
        let i = entry(s)
        let kind: FrameKind = i.stands == .skipped ? .skipped : .one(of: i.withYou)
        let theirs = kind == .gate || kind == .yours || kind == .passed
        var picture: String?
        if kind == .made || kind == .yours || kind == .passed {
            for (k, p) in zip(i.kinds, i.pictures) where k == .made || k == .yours { picture = p ?? picture }
        }
        let onIt = kind == .now || kind == .broke || kind == .held
        return StepLine(step: s, kind: kind, at: i.at, picture: picture, mark: s.isIconic || theirs ? nil : i.you,
                        inFrame: !onIt && picture == nil && s.human != nil && (s.isIconic || theirs), says: says(i, s))
    }

    // What a step in the list says about itself
    private func says(_ i: ReelItem, _ s: Step) -> String {
        let words: String
        switch i.stands ?? .todo {
        case .skipped: words = W.skipped
        case .done:
            let worked = s.worked ?? 0
            let took = W.minutes(worked > 0 ? worked : s.rounds.reduce(0) { $0 + ($1.worked ?? 0) })
            // How many drafts it went through stands here, not on the card
            words = Self.said([took.isEmpty ? W.stepDone : took, s.rounds.isEmpty ? "" : W.rounds(s.rounds.count, s.isFilm)], ", ")
        case .yours: words = W.yourTurn
        // Working on the person's notes: the status's title says so, "Working on your 3 notes"
        case .works: words = i.at && s.round?.you?.did == "notes" ? status.title : W.working
        case .stopped: words = W.stopped
        case .rests: words = i.at && chip?.tone == .held ? W.paused : W.stepNotFinished
        case .todo: words = i.at ? W.stepComesNext : s.human != nil ? W.withYou : ""
        }
        let passed = i.stands == .done ? s.passed.map { W.notAsked($0.why) } : nil
        return Self.said([Self.said([words, i.count], ", "), passed ?? ""], ". ")
    }

    private static func said(_ words: [String], _ between: String) -> String { words.filter { !$0.isEmpty }.joined(separator: between) }
}

nonisolated extension [Step] {
    /// "5 steps, 2 of them with you"
    static func withYou(_ steps: [Step]) -> String {
        let all = steps.flat
        return W.stepsWithYou(all.count, all.count { $0.human != nil })
    }
}
