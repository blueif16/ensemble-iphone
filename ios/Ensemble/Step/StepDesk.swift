import Foundation

/// What a step's page has in front, and what the person does there: which draft, the newer one that came meanwhile, the notes, the answer. Everything
/// that is written is in `phone.notes`, from the first letter. As phone/screens/step.js, without its drawing. A file that an agent asks about
/// (`ensemble review`) has the same page: its review stands for the step.
@Observable
final class StepDesk {
    let chat, id: String
    let phone: Phone
    /// It isn't a step but a file that an agent asks about; `id` is the review's then, and `chat` is empty when it has none
    let review: Review?

    /// The step, as the computer has it now
    private(set) var step: Step?
    /// The draft in front
    private(set) var front: Round?
    /// A newer draft has come in, and the one in front stays until the person goes on
    private(set) var came = false
    /// What went out from here and isn't in the computer's state yet
    private(set) var sent: Sent?
    /// The picture in front, of several
    var picture: String?
    /// Counts what went out, for the touch that answers it
    private(set) var answers = 0
    /// Of a review: its answer is on the way; it was answered somewhere else; or why the answer wasn't taken
    private(set) var sending = false
    private(set) var gone = false
    private(set) var problem: String?
    /// What they say instead of typing it, while the film goes on (Say/SaysNote.swift)
    let saying: Saying

    @ObservationIgnored private var opened = false
    /// The SHA-256 of a review's file as this page has shown it. By now another may lie there
    @ObservationIgnored private var saw: String?
    /// Where a film goes on when the person changes from one draft to another
    @ObservationIgnored private(set) var second: Double?
    /// Whether the film in front was begun, and its second
    @ObservationIgnored private var began: () -> Bool = { false }
    @ObservationIgnored private var stands: () -> Double = { 0 }
    @ObservationIgnored private var pause: () -> Void = {}
    @ObservationIgnored private var seek: (Double) -> Void = { _ in }

    /// This film is in front now
    func hold(_ film: FilmPlayer) {
        began = { [weak film] in film?.began ?? false }
        stands = { [weak film] in film?.second ?? 0 }
        pause = { [weak film] in film?.pause() }
        seek = { [weak film] in film?.seek($0) }
        saying.keepsRunning(film)
    }

    init(_ phone: Phone, chat: String, step: String, saying: Saying = Saying()) {
        (self.phone, self.chat, id, review, self.saying) = (phone, chat, step, nil, saying)
        saying.goes = { [weak self] in self?.says() }
    }
    init(_ phone: Phone, review: Review, id: String) {
        (self.phone, chat, self.id, self.review, saying) = (phone, review.thread_id ?? "", id, review, Saying())
        let its = review.step(id)
        (step, front, opened) = (its, its.round, true)
        saying.goes = { [weak self] in self?.says() }
    }

    private var topic: ChatTopic { phone.chat(chat) }
    var notes: Notes.Of { phone.notes.get(chat, id) }
    private func change(_ how: (inout Notes.Of) -> Void) { phone.notes.set(chat, id, how) }

    // ---------- what is in front ----------

    /// The chat has something new.
    func look() {
        if review != nil { return }
        let was = step
        guard let s = topic.workflow?.steps.flat.first(where: { $0.id == id }) else { return step = nil }
        step = s
        let last = s.round
        if !opened {
            opened = true
            front = last
            // The page was closed on one draft and opens on the next: the notes are still about the one before
            let left = notes.list.filter(isOld)
            if let one = left.last, notes.told != s.version() {
                change { ($0.told, $0.back) = (s.version(), Notes.Back(why: .notes, about: one.draft, count: left.count)) }
            }
        } else if let was, was.version() != s.version() {
            sent = nil
            // A newer draft never takes the film away from under the person: it says that it is there
            let same = s.rounds.first { $0.version == was.version(front) }
            if same != nil, began() || !notes.list.isEmpty || notes.writing != nil || saying.now != nil, notes.back == nil { came = true }
            front = came ? same : last
        } else {
            front = s.rounds.first { $0.version == s.version(front) } ?? last
        }
        if sent != nil, s.status != .waiting || last?.you != nil { sent = nil }
    }

    func show(_ round: Round?) {
        second = came || !began() ? nil : stands()
        front = round
        came = false
    }

    var isLatest: Bool { front == nil || front == step?.round }
    var isFilm: Bool { step.map { Kinds.isFilm(Step.some(front?.show) ?? $0.show, view: $0.view) } ?? false }

    /// What the person calls a draft: "Draft 2", or the step when there is only one version of it
    func name(_ round: Round? = nil) -> String {
        guard let step else { return "" }
        if review != nil { return step.label }
        return isFilm || step.rounds.count > 1 ? step.draft(round ?? front).words : step.label
    }
    private var newest: String { name(step?.round) }

    enum Subject: Equatable { case film(String), pictures([String]), text(String), none }

    /// What is drawn of the draft in front
    var subject: Subject {
        guard let step else { return .none }
        let show = Step.some(front?.show) ?? Step.some(step.show)
        let what = show.flatMap { $0.hasPrefix("http:") || $0.hasPrefix("https:") ? nil : $0 }
        if isFilm { return what.map(Subject.film) ?? .none }
        // `pictures` are those of the newest draft. Of one before there is only its own picture
        let folder = isLatest ? step.pictures : front?.picture.map { [$0] } ?? []
        if !folder.isEmpty { return .pictures(folder) }
        guard let what else { return .none }
        if Kinds.isPicture(what) { return .pictures([what]) }
        return Kinds.isText(what, view: step.view) ? .text(what) : .none
    }
    /// The picture in front. Until the person goes on to another it is the first
    private var pictured: String? {
        guard case .pictures(let all) = subject else { return nil }
        return picture.flatMap { all.contains($0) ? $0 : nil } ?? all.first
    }
    /// The picture that stands for what is in front: a film's own, or the one of several. A text has none
    var face: String? {
        guard case .film(let path) = subject else { return pictured }
        return Step.some(front?.picture) ?? "\(path)#t=0"
    }
    /// The picture in front is the one that is chosen
    var chooses: Bool { step?.ask == "choose" && pictured != nil }
    var takesNotes: Bool { phone.account.may && step?.status == .waiting && !gone && !sending }
    /// This file was shown, and it was this one: its SHA-256, when it was the file itself and not a smaller picture of it
    func shown(_ path: String, _ version: String?) { if let version, path == review?.path { saw = version } }
    /// The computer it is on
    var its: Computer { phone.whose(review == nil ? chat : id) }

    // ---------- the notes ----------

    /// The notes as they stand on the draft in front, with the one that is being written. On a draft before the newest one there is only that
    var pins: [Pin] {
        let writing = notes.writing
        let kept = isLatest ? notes.list.enumerated().filter { $0.element.id != writing?.id }.map { Self.pin($0.element, $0.offset + 1) } : []
        return kept + (writing.map { [Self.pin($0, nil)] } ?? [])
    }
    private static func pin(_ x: Note, _ n: Int?) -> Pin { Pin(id: x.id, n: n, at: x.at, spot: spot(x.place), path: path(x.place), line: line(x.place)) }

    /// Where a note is: its second, or which of the pictures it is on
    func `where`(_ x: Note) -> String? {
        if let at = x.at { return W.clock(at) }
        guard case .pictures(let all) = subject, let i = Self.path(x.place).flatMap(all.firstIndex) else { return nil }
        return W.pictureNo(i + 1)
    }

    /// Written on an earlier draft than the newest one
    func isOld(_ x: Note) -> Bool { x.of?.isEmpty == false && x.of != step?.version() }

    /// A note's place: the thing, the spot in it, and a text's line
    static func path(_ place: String?) -> String? { place.flatMap { $0.split(separator: "#", omittingEmptySubsequences: false).first.map(String.init) }.flatMap(Step.some) }
    static func spot(_ place: String?) -> CGPoint? {
        guard let place, let at = place.range(of: "xywh=percent:") else { return nil }
        let xy = place[at.upperBound...].split(separator: ",").prefix(2).compactMap { Double($0.prefix { $0.isNumber || $0 == "." }) }
        return xy.count == 2 ? CGPoint(x: xy[0], y: xy[1]) : nil
    }
    static func line(_ place: String?) -> Int? { place.flatMap { p in p.range(of: "#L").flatMap { Int(p[$0.upperBound...].prefix { $0.isNumber }) } } }
    private static func percent(_ x: Double) -> String { JSON.number((x * 10).rounded() / 10).text }

    func begin(place: String? = nil, quote: String? = nil) {
        // Another passage while one is written: that is where it belongs, and what was typed stays
        if let place, notes.writing != nil {
            return change {
                $0.writing?.place = place
                $0.writing?.quote = quote
            }
        }
        if let one = note(place: place, quote: quote) { begin(one) }
    }
    /// One on what is in front, without its words
    func note(place: String? = nil, quote: String? = nil) -> Note? {
        guard let step else { return nil }
        return Note(id: UUID().uuidString.lowercased(), at: isFilm ? stands() : nil, place: place ?? pictured, of: step.version(front), show: Step.some(front?.show) ?? step.show, draft: name(), quote: quote)
    }
    private func begin(_ note: Note) {
        guard takesNotes else { return }
        saying.end()
        pause()
        change { $0.writing = note }
    }

    /// Shows what a note is about
    func look(at note: Note) {
        if let at = note.at { seek(at) }
        if case .pictures(let all) = subject, let path = Self.path(note.place), all.contains(path) { picture = path }
    }

    func edit(_ note: Note) {
        look(at: note)
        var note = note
        note.old = true
        begin(note)
    }

    /// A tap on the picture says where, in hundredths
    func mark(_ at: CGPoint, on path: String? = nil) {
        let thing = path ?? Step.some(front?.show) ?? step?.show ?? ""
        let place = "\(thing)#xywh=percent:\(Self.percent(at.x)),\(Self.percent(at.y))"
        if notes.writing == nil { begin(place: place) } else { change { $0.writing?.place = place } }
    }

    /// The person goes on in the film, or to another picture, and the note that is being written goes along
    func moved() {
        guard let note = notes.writing else { return }
        if note.at != nil { change { $0.writing?.at = stands() } } else if let pictured, Self.path(note.place) != pictured { change { $0.writing?.place = pictured } }
    }

    func type(_ words: String) { change { $0.writing?.words = words } }

    func keepNote() {
        guard var one = notes.writing else { return }
        one.words = one.words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !one.words.isEmpty else { return }
        one.old = nil
        put(one)
        change { $0.writing = nil }
    }
    /// Among the others at its second, or in place of what it was
    func put(_ note: Note) {
        change { its in
            if let i = its.list.firstIndex(where: { $0.id == note.id }) { its.list[i] = note } else { its.list.append(note) }
            its.list = its.list.enumerated().sorted { ($0.element.at ?? 0, $0.offset) < ($1.element.at ?? 0, $1.offset) }.map(\.element)
        }
    }

    /// What was typed is only thrown away when the person closes it (`drop`)
    func close(drop: Bool) {
        guard let w = notes.writing else { return }
        if !drop, !w.words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return keepNote() }
        change { $0.writing = nil }
    }

    func remove(_ id: String) { change { $0.list.removeAll { $0.id == id } } }

    // ---------- answering ----------

    /// What an answer is about: the draft that was in front when the button was pressed, and its picture; of a review which file was shown. The draft of a step that
    /// shows nothing is the empty text
    struct Pressed { fileprivate let version, name: String, picture, file: String? }

    /// Does this once the last words are in that were said. Another draft may come before that. It isn't what the person answered, so the answer goes
    /// out for the one that was, and the computer refuses it
    func press(_ act: @escaping (Pressed) -> Void) {
        let its = Pressed(version: step?.version(front) ?? "", name: name(), picture: pictured, file: saw)
        saying.then { act(its) }
    }

    /// `went`: as soon as it is on its way, before the computer has said anything
    func approve(_ its: Pressed, went: () -> Void = {}) async -> Bool {
        guard step != nil else { return false }
        answers += 1
        let entry = phone.outbox.put("step.approve", ["chat": .string(chat), "step": .string(id), "version": .string(its.version)], about: its.name)
        went()
        switch await phone.outbox.came(entry) {
        case .success?:
            sent = Sent(did: .approved)
            return true
        case .failure(let why)? where why.code == "stale": (came, front) = (false, self.step?.round) // `phone.notes` has what to say
        default: break
        }
        return false
    }

    func send(_ its: Pressed) {
        let k = notes.list.count
        phone.notes.send(chat, id, version: its.version, about: its.name)
        (came, sent) = (false, Sent(did: .notes, notes: k))
        answers += 1
    }

    func choose(_ its: Pressed) {
        guard let picked = its.picture else { return }
        phone.outbox.put("step.send", ["chat": .string(chat), "step": .string(id), "version": .string(its.version), "notes": [["words": .string(W.thisOne), "place": .string(picked)]]], pressed: true)
        sent = Sent(did: .chose)
        answers += 1
    }

    func takeBack(_ entry: Entry) {
        if entry.list != nil { phone.notes.takeBack(entry) }
        sent = nil
        phone.outbox.drop(entry.id)
    }

    func gotIt() { change { $0.back = nil } }

    /// The answer to a review, with the notes as its words. True when the page has done what it is for: the answer has arrived, or is kept on the phone
    func answer(_ approved: Bool, _ its: Pressed) async -> Bool {
        guard let review, !sending, !gone else { return false }
        let words = Reviewed.words(notes.list), live = self.its.live
        (sending, problem) = (true, nil)
        answers += 1
        let entry = phone.outbox.put(
            "window.answer", ["id": .string(id), "answer": Reviewed.answer(review, approved: approved, words: words, version: its.file)],
            said: [approved ? "\(W.approve): \(Reviewed.name(review.path))" : "", words].filter { !$0.isEmpty }.joined(separator: "\n"), chat: review.thread_id)
        if live {
            phone.outbox.inFront = entry.id
            if case .failure(let why)? = await phone.outbox.came(entry) {
                sending = false
                if why.code == "gone" {
                    gone = true
                    phone.asks.drop(id)
                } else { problem = why.words.isEmpty ? W.failed : why.words }
                return false
            }
        }
        change { $0 = Notes.Of() }
        phone.asks.drop(id)
        return true
    }
    /// The agent no longer waits
    func ended() { if !sending { gone = true } }

    // ---------- what stands there ----------

    struct News: Equatable {
        var title, line: String
    }
    /// What is said about what came back. Nothing while a note is written, or when the draft it was for is the newest again
    var said: News? {
        guard !came, !writes, let back = notes.back, let step, back.of == nil || back.of != step.version() else { return nil }
        let called = its.called
        let line = switch back.why {
        case .approval: W.newerApproval(back.about ?? "", called)
        case .notes: W.newerNotes(back.about ?? "", back.count ?? 0)
        case .refused: back.words.flatMap(Step.some) ?? W.noLonger
        }
        return News(title: back.why == .refused ? W.notTaken(called) : W.newerWatch(newest), line: line)
    }

    var waits: Bool { review == nil ? step?.isYours(topic.turn) ?? false : !gone }
    var writes: Bool { notes.writing != nil && waits }
    private var pending: Sent? { phone.outbox.done(chat, id) }

    /// The last drafts to change between, when there is more than one
    var drafts: [Round] { step.map { $0.rounds.count < 2 || writes ? [] : Array($0.rounds.suffix(3)) } ?? [] }

    /// Nobody asked them about this draft
    var alone: String? {
        guard !writes, front?.you == nil, let alone = front?.passed else { return nil }
        return W.notAsked(alone.why)
    }

    struct Before: Equatable {
        /// Nothing when it is about the draft in front
        var title: String?
        var first: String
        var more: Int
    }
    /// What the person said: on the draft in front, or the time before while that one waits for them
    var before: Before? {
        guard let step, !writes else { return nil }
        let open = waits && isLatest
        guard let of = open ? step.rounds.dropLast().last : front, let you = of.you, let first = you.first.flatMap(Step.some) else { return nil }
        let k = max(1, you.notes ?? 1)
        return Before(title: open ? W.lastTime(name(of), k) : nil, first: first, more: k - 1)
    }

    enum Foot: Equatable {
        /// It waits on this phone for its computer. `back`: it can be taken back
        case kept(title: String, line: String, back: Entry?)
        case newer(title: String, line: String, button: String, film: Bool)
        case moment
        /// Nothing to do at this step. `next`: another one that waits
        case state(Status, next: String?)
        case older(back: String)
        case look
        case answer(Status)
    }

    var foot: Foot? {
        // The button stays under the finger until they have let go, whatever comes in
        let speaks = saying.now != nil
        if let review { return gone && !speaks ? nil : phone.account.may ? .answer(Status(tone: .turn, kind: .step, title: name(), line: review.why)) : .look }
        guard let step, let st = status(topic.workflow, topic.turn, pending ?? sent) else { return nil }
        var mine = st
        (mine.tone, mine.kind, mine.title) = (.turn, .step, W.ready(step.whatWaits))
        if speaks { return .answer(mine) }
        let pending = pending
        if let pending, pending.kept { return .kept(title: st.title, line: st.line, back: pending.entry?.went == true ? nil : pending.entry) }
        if came, !isLatest { return .newer(title: W.newerWatch(newest), line: W.newerWhile(name(), notes.list.count), button: isFilm ? "\(W.watch) \(newest)" : W.look, film: isFilm) }
        if !waits || sent != nil || pending != nil {
            if pending?.did == .approved { return .moment }
            return .state(st, next: st.waits.flatMap { $0.id == step.id ? nil : $0.id })
        }
        if !isLatest { return .older(back: W.backTo(newest)) }
        return phone.account.may ? .answer(mine) : .look
    }
}

/// A note on what is in front: at a second, at a spot (in hundredths), or both. `n`: its number, none while it is written
struct Pin: Identifiable, Equatable {
    let id: String
    var n: Int?
    var at: Double?
    var spot: CGPoint?
    var path: String?
    /// Of a text
    var line: Int?
}
