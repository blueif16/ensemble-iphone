import Foundation

/// What the example's computer has (Example.swift): a film whose second draft waits, two posters to choose from, a question, an agent at work, and a chat
/// that is over. An agent's answers there are written down here too, and each of them says that it is an example. The files lie in Resources/Example.
struct ExampleThings {
    struct Talk {
        var chat: Chat
        var items: [Item]
        /// What its agent goes on with, whatever the person asks in between
        var goesOn: String?

        fileprivate(set) var question: Question? {
            get {
                for case .question(let q) in items where q.answered == nil { return q }
                return nil
            }
            set { if let q = newValue, let i = items.firstIndex(where: { $0.id == q.id }) { items[i] = .question(q) } }
        }
        /// The step that waits for the person
        fileprivate var waits: Step? { chat.workflow?.steps.first { $0.isYours() } }
        /// The one they have answered, and nobody has done anything about it yet
        var answered: Step? { chat.workflow?.steps.first { $0.status == .waiting && $0.round?.you != nil } }
    }

    private(set) var talks: [Talk] = [ferry, titles, posters, tram, mug]
    let projects = [Project(id: "films", title: "Short films", folder: "/Short films", last: ago(2)), Project(id: "shop", title: "Noodle shop", folder: "/Noodle shop", last: ago(20))]
    private var begun = 0

    // ---------- what a computer shows of it ----------

    /// The things of a list, or of a chat by its id. Nothing where there is none
    func shown(_ what: String, _ chat: String) -> [Item]? {
        switch what {
        case "inbox": talks.compactMap(waiting)
        case "chats": projects.map(Item.project) + talks.map { .chat($0.chat) }
        case "chat": talks.first { $0.chat.id == chat }.map(Self.whole)
        case "machine":
            [.machine(Machine(id: "machine", name: W.exampleName, agents: ["Claude", "Codex"], instances: [Instance(id: "claudeAgent", name: "Claude"), Instance(id: "codex", name: "Codex")]))]
        case "files": files
        default: []
        }
    }

    private static func whole(_ t: Talk) -> [Item] { [.chat(t.chat)] + (t.chat.workflow.map { [.workflow($0)] } ?? []) + t.items }

    private func waiting(_ t: Talk) -> Item? {
        guard t.chat.state == .waiting else { return nil }
        if var q = t.question {
            q.chat = t.chat.id
            q.title = t.chat.title
            return .question(q)
        }
        return t.waits.map { s in .step(StepWaits(id: "\(t.chat.id)/\(s.id)", chat: t.chat.id, title: t.chat.title, step: s.id, workflow: t.chat.workflow, picture: s.round?.picture, seconds: s.round?.seconds, at: s.round?.at ?? "")) }
    }

    private var files: [Item] {
        let drafts = talks.first { $0.chat.id == "ferry" }?.chat.workflow?.steps.last?.rounds.compactMap(\.show) ?? []
        let paths = (Self.sketches + drafts).map { "/Short films/First ferry/\($0)" } + ["/Short films/Night tram/tram.webp"] + Self.both.map { "/Noodle shop/Winter solstice/\($0)" }
        let all: [Item] = paths.map { .file(FileEntry(id: $0, size: 0)) }
        return [.root(Root(id: "films", path: "/Short films", project: "films")), .root(Root(id: "shop", path: "/Noodle shop", project: "shop"))] + all
    }

    // ---------- what changes in it ----------

    subscript(_ chat: String) -> Talk {
        get { talks.first { $0.chat.id == chat }! }
        set { talks[talks.firstIndex { $0.chat.id == chat }!] = newValue }
    }

    func has(_ chat: String) -> Bool { talks.contains { $0.chat.id == chat } }

    /// The agent does this now
    mutating func works(_ chat: String, _ doing: String) {
        if self[chat].chat.state != .working { self[chat].chat.since = Self.ago(0) }
        self[chat].chat.state = .working
        self[chat].chat.doing = doing
        settle(chat)
    }

    /// The agent has said something, and is done with what it was asked
    mutating func says(_ chat: String, _ words: String) {
        self[chat].items.append(Self.agent(words, 0))
        rests(chat)
    }

    /// The person has: `files` with it
    mutating func hears(_ chat: String, _ words: String, files: [String] = []) { self[chat].items.append(Self.person(words, 0, files: files)) }

    mutating func stops(_ chat: String) {
        self[chat].chat.state = .paused
        self[chat].chat.doing = nil
        self[chat].chat.since = Self.ago(0)
        settle(chat)
    }

    mutating func answers(_ chat: String, _ with: JSON) -> String {
        guard var q = self[chat].question else { return "" }
        let its = with["words"]?.string ?? q.choices.first { $0.id == with["choice"]?.string }?.label ?? ""
        q.answered = its
        self[chat].question = q
        self[chat].chat.asks = nil
        return its
    }

    /// The person's word on a step, or nothing: then it waits for one again
    mutating func answers(_ chat: String, _ step: String, _ you: You?) {
        change(chat, step) { $0.rounds[$0.rounds.count - 1].you = you }
        // Asked again now, so it counts as asked after what the person has said
        if you == nil { change(chat, step) { $0.rounds[$0.rounds.count - 1].at = Self.ago(0) } }
    }

    mutating func finishes(_ chat: String, _ step: String) { change(chat, step) { $0.status = .done } }

    /// Whether there is another draft: there is one
    mutating func drawsAgain(_ chat: String, _ step: String) -> Bool {
        guard chat == "ferry", self[chat].chat.workflow?.steps.last?.rounds.count == 2 else { return false }
        change(chat, step) {
            $0.rounds.append(Self.draft(3, 0, "Does the bicycle fit in?"))
            $0.show = $0.round?.show
            $0.picture = $0.round?.picture
        }
        return true
    }

    mutating func begins(_ words: String, agent: String?, project: String?, workflow: Workflow? = nil) -> String {
        begun += 1
        let title = String((words.split(whereSeparator: ".\n?!".contains).first ?? words[...]).prefix(48)), id = "new-\(begun)"
        var chat = Chat(id: id, title: title, agent: agent == "codex" ? "Codex" : "Claude", last: Self.ago(0), project: project)
        chat.workflow = workflow.map { Flow(id: "workflow", project: title, from: $0.id.replacing("built-in:", with: ""), steps: $0.steps) }
        talks.append(Talk(chat: chat, items: []))
        hears(id, words)
        return id
    }

    mutating func rename(_ chat: String, _ title: String) { self[chat].chat.title = title }
    mutating func pin(_ chat: String, _ yes: Bool) { self[chat].chat.pinned = yes }
    mutating func archive(_ chat: String) { talks.removeAll { $0.chat.id == chat } }

    private mutating func change(_ chat: String, _ step: String, _ how: (inout Step) -> Void) {
        guard let i = self[chat].chat.workflow?.steps.firstIndex(where: { $0.id == step }) else { return }
        how(&self[chat].chat.workflow!.steps[i])
    }

    // Nobody works on what was asked any more: it waits for the person, or goes on with what it was at, or is over
    private mutating func rests(_ chat: String) {
        let its = self[chat]
        self[chat].chat.state = its.question != nil || its.waits != nil ? .waiting : its.goesOn == nil ? .idle : .working
        self[chat].chat.doing = self[chat].chat.state == .working ? its.goesOn : nil
        self[chat].chat.since = Self.ago(0)
        self[chat].chat.last = Self.ago(0)
        settle(chat)
    }

    // The chip that the computer gives the chat's workflow
    private mutating func settle(_ chat: String) {
        guard let flow = self[chat].chat.workflow else { return }
        let (tone, word): (Tone, String) = switch self[chat].chat.state {
        case .waiting: (.yours, "Your turn")
        case .working: (.agent, "Working")
        case .paused, .stopped: (.held, "Paused")
        case .idle: flow.steps.allSatisfy(\.over) ? (.over, "Done") : (.fresh, "Not started")
        }
        self[chat].chat.workflow!.tone = tone
        self[chat].chat.workflow!.word = word
    }

    // ---------- what an agent answers ----------

    static let nobodyReads = "This is an example, so no agent reads what you write here. When this phone is connected to your computer, the agent there answers you in the chat."
    static func titled(_ title: String) -> String { "“\(title)” it is. This is an example, so it ends here. On your own computer I'd put the title on the poster now." }
    static let chosen = "Good, I'll take that one. This is an example, so it ends here. On your own computer I'd make the file for the printer now."
    static let approved = "The film is finished. This is an example, so it isn't saved anywhere. On your own computer it would be in the project's folder now."
    static let another = "Draft 3 is ready. The first scene is lighter, and where the captain was there's a bicycle on the deck now.\n\nThis is an example, so I had this draft ready before you wrote. On your own computer the agent works through your notes."
    static let noOther = "Your notes are here. This is an example, though, and there's nothing newer in it to show you. So it still waits for you."

    // ---------- what there is at the beginning ----------

    static func ago(_ minutes: Double) -> String { (Date.now - minutes * 60).ISO8601Format() }

    private static var count = 0
    private static func next() -> String {
        count += 1
        return "item:\(count)"
    }
    private static func person(_ text: String, _ min: Double, files: [String] = []) -> Item { .person(Said(id: next(), text: text, files: files, at: ago(min))) }
    private static func agent(_ text: String, _ min: Double) -> Item { .agent(Said(id: next(), text: text, at: ago(min))) }
    private static func work(_ steps: [String], _ seconds: Double, _ min: Double) -> Item { .work(Work(id: next(), steps: steps, seconds: seconds, at: ago(min))) }
    private static func shown(_ pictures: [String], _ min: Double, _ note: String) -> Item { .shown(Shown(id: next(), view: "images", show: pictures[0], pictures: pictures, picture: pictures[0], note: note, at: ago(min))) }

    private static let sketches = (1...6).map { "boards/sketch-\($0).webp" }
    private static let both = ["posters/poster-red.webp", "posters/poster-yellow.webp"]

    /// Its picture is the lighthouse, in the fifth scene
    private static func draft(_ k: Int, _ min: Double, _ look: String? = nil, _ you: You? = nil) -> Round {
        Round(version: "film-v00\(k).mp4@1", show: "film-v00\(k).mp4", look: look, picture: "film-v00\(k).mp4#t=9", seconds: 12, at: ago(min), worked: 760, you: you)
    }

    private static var ferry: Talk { Talk(
        chat: Chat(id: "ferry", title: "First ferry", agent: "Claude", state: .waiting, since: ago(2), last: ago(2), project: "films", workflow: Flow(id: "workflow", project: "First ferry", from: "short-film", steps: [
            Step(id: "storyboard", label: "Storyboard", status: .done, ask: "approve", view: "storyboard", show: "boards/", pictures: sketches, picture: sketches[0], worked: 540, rounds: [
                Round(version: "boards/@1", show: "boards/", picture: sketches[0], at: ago(70), worked: 540, you: You(did: "approved", notes: 1, first: "Can the sun be up when they pass the lighthouse?", at: ago(64))),
            ]),
            Step(id: "sound", label: "Sound", status: .done, worked: 300),
            Step(id: "film", label: "Film", status: .waiting, ask: "approve", view: "video", show: "film-v002.mp4", picture: "film-v002.mp4#t=9", worked: 1840, rounds: [
                draft(1, 48, nil, You(did: "notes", notes: 1, first: "The pace is good. Now in colour, please.", at: ago(40))), draft(2, 2, "Is the first scene too dark?"),
            ]),
        ], tone: .yours, word: "Your turn")),
        items: [
            person("Make a short film about the first ferry of the day. About twelve seconds, with sound but no voice.", 90),
            work(["Read the workflow", "Wrote the storyboard", "Drew 6 pictures"], 540, 72),
            shown([sketches[3], sketches[4]], 70, "The captain, and the lighthouse that they pass"),
            agent("The storyboard is ready. It has six pictures and goes from the dark harbour to the pier on the other side, where two people are waiting.", 70),
            person("I like it. Can the sun be up when they pass the lighthouse?", 64),
            work(["Drew the scenes", "Made the sound", "Rendered the film"], 760, 49),
            agent("Draft 1 is done. It's still in pencil, so you can look at the pace first.", 48),
            person("The pace is good. Now in colour, please.", 40),
            work(["Read your note", "Coloured six scenes", "Rendered the film"], 1080, 3),
            agent("Draft 2 is ready, and it's in colour now. The first scene is quite dark, because it's still night there. Tell me if it's **too** dark.", 2),
        ]) }

    private static var titles: Talk { Talk(
        chat: Chat(id: "titles", title: "A title for the ferry film", agent: "Claude", state: .waiting, asks: .question, since: ago(9), last: ago(9), project: "films"),
        items: [
            person("The ferry film needs a title. It has to be short enough for a poster.", 12),
            agent("Here are three. Each of them fits on one line:\n\n1. **First Boat Out**\n2. **Ten Past Six**\n3. **Before the Town Wakes**\n\nI'd take the second one, because that's the time on the sign at the end of the film.", 10),
            .question(Question(id: "title", title: "Title", words: "Which title should I put on the poster?", choices: [
                Choice(id: "a", label: "First Boat Out"), Choice(id: "b", label: "Ten Past Six", about: "The one I'd take"), Choice(id: "c", label: "Before the Town Wakes"),
            ], own_words: true, at: ago(9))),
        ]) }

    private static var posters: Talk { Talk(
        chat: Chat(id: "posters", title: "Winter solstice posters", agent: "Codex", state: .waiting, since: ago(20), last: ago(20), project: "shop", workflow: Flow(id: "workflow", project: "Winter solstice", from: "posters", steps: [
            Step(id: "posters", label: "Posters", status: .waiting, ask: "choose", view: "images", show: "posters/", pictures: both, picture: both[0], worked: 620, rounds: [
                Round(version: "posters/@1", show: "posters/", look: "Which one should hang in the window?", picture: both[0], at: ago(20), worked: 620),
            ]),
        ], tone: .yours, word: "Your turn")),
        items: [
            person("The noodle shop wants a poster for the winter solstice. Make two, so that they can choose.", 45),
            work(["Read the workflow", "Drew 2 posters"], 620, 21),
            agent("Both posters are ready. The red one looks warmer, and the yellow one is easier to see from across the street.", 20),
        ]) }

    private static var tram: Talk { Talk(
        chat: Chat(id: "tram", title: "Night tram", agent: "Codex", state: .working, doing: rain, since: ago(7), last: ago(1), project: "films", workflow: Flow(id: "workflow", project: "Night tram", from: "short-film", steps: [
            Step(id: "storyboard", label: "Storyboard", status: .done, ask: "approve", view: "storyboard", show: "tram.webp", picture: "tram.webp", worked: 410, rounds: [
                Round(version: "tram.webp@1", show: "tram.webp", picture: "tram.webp", at: ago(35), worked: 410, you: You(did: "approved", at: ago(30))),
            ]),
            Step(id: "scenes", label: "Scenes", status: .doing, steps: (1...6).map { Step(id: "scene-\($0)", label: "Scene \($0)", status: $0 < 3 ? .done : $0 == 3 ? .doing : .todo) }, since: ago(7)),
            Step(id: "sound", label: "Sound", status: .todo),
            Step(id: "film", label: "Film", status: .todo, ask: "approve", view: "video"),
        ], tone: .agent, word: "Working")),
        items: [
            person("Now one about the last tram at night, in the rain.", 50),
            work(["Read the workflow", "Drew the tram"], 410, 36),
            shown(["tram.webp"], 35, "The tram, with one passenger left"),
            person("Lovely. Go on with it.", 30),
            agent("I'm drawing the scenes now. You get the film when all six are done.", 7),
        ], goesOn: rain) }
    private static let rain = "Drawing the rain"

    private static var mug: Talk { Talk(
        chat: Chat(id: "mug", title: "Enamel mug", agent: "Claude", last: ago(1580)),
        items: [
            person("I need a picture of the red mug on a pier in the morning, with a bit of fog.", 1590),
            shown(["mug.webp"], 1580, "The mug on the pier"),
            agent("Here it is. I put it on wet wood, so that the red stands out.", 1580),
        ]) }

    static let workflows = [
        Workflow(id: "built-in:short-film", title: "Short film", about: "A film of a few drawn scenes, with sound.", steps: [
            Step(id: "storyboard", label: "Storyboard", status: .todo, ask: "approve", view: "storyboard"), Step(id: "sound", label: "Sound", status: .todo), Step(id: "film", label: "Film", status: .todo, ask: "approve", view: "video"),
        ]),
        Workflow(id: "built-in:posters", title: "Posters", about: "A few versions of a poster, and you pick one.", steps: [Step(id: "posters", label: "Posters", status: .todo, ask: "choose", view: "images")]),
    ]
}
