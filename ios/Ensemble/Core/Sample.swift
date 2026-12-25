#if DEBUG
import CoreGraphics
import Foundation
import ImageIO

// The stand-in's computer (phone/dev/core.mjs) without a connection, for pictures and previews: one of each thing the Inbox can hold, chats in each
// state, steps with films, pictures and a text, questions of each kind. Two computers, of which one is off.
extension Phone {
    static let sample = Sample.make()
    /// One that is connected and has nothing yet
    static let empty = Sample.make(empty: true)
}

private enum Sample {
    static let studio = String(repeating: "5a", count: 16)
    static let laptop = String(repeating: "7c", count: 16)

    static func make(empty: Bool = false) -> Phone {
        let folder = URL.temporaryDirectory.appending(path: "ensemble-sample-\(empty ? "empty" : "full")-\(ProcessInfo.processInfo.processIdentifier)")
        try? FileManager.default.removeItem(at: folder)
        let phone = Phone(folder: folder, wires: Wires(joined: { [] }, forget: { _ in }, connect: { _, _ in Silent() }, carrier: { nil }, handed: { nil }))
        let all = empty ? [Device(id: studio, name: "Studio")] : [Device(id: studio, name: "Studio"), Device(id: laptop, name: "MacBook")]
        phone.pretend(Joined(id: String(repeating: "0", count: 32), used: .now, rights: "take_part", computers: all, again: false), away: empty ? [:] : [laptop: .now - 47 * 60])
        phone.files.drawn = drawn
        if empty {
            for what in [Watched.inbox, .chats, .machine, .files, .asks] { phone.show(what, studio, []) }
            phone.show(.machine, studio, [machine("Studio", "macOS 26", "M4 Max")])
            return phone
        }
        for (computer, talks, more) in [(studio, studioTalks, studioInbox), (laptop, laptopTalks, laptopInbox)] {
            phone.show(.inbox, computer, talks.compactMap(\.waits) + more)
            phone.show(.chats, computer, projects(computer) + talks.map { .chat($0.chat) })
            for t in talks { phone.show(chat: Far.far(computer, t.chat.id), [.chat(t.chat)] + (t.chat.workflow.map { [.workflow($0)] } ?? []) + t.items) }
        }
        phone.show(.machine, studio, [machine("Studio", "Windows 11", "RTX 4090, 24 GB")])
        phone.show(.machine, laptop, [machine("MacBook", "macOS 26", "M4 Pro")])
        phone.show(.files, studio, files)
        phone.show(.files, laptop, [])
        phone.show(.asks, studio, [review])
        phone.show(.asks, laptop, [])
        phone.give(studio, [Project(id: "acme", title: "Acme", folder: "C:\\Users\\me\\Acme", last: ago(300)), Project(id: "shop", title: "shop", folder: "C:\\Users\\me\\shop", last: ago(5760))], workflows)
        phone.give(laptop, [], [workflows[1]])
        return phone
    }

    private final class Silent: Wire {
        func send(_ frame: Frame, to computer: String) {}
        func close() {}
    }

    // ---------- the parts ----------

    static func ago(_ minutes: Double) -> String { (Date.now - minutes * 60).ISO8601Format() }

    private static var count = 0
    private static func next() -> String {
        count += 1
        return "item:\(count)"
    }

    struct Talk {
        var chat: Chat
        var items: [Item]
        var waits: Item?
    }

    private static func person(_ text: String, _ min: Double, files: [String] = []) -> Item { .person(Said(id: next(), text: text, files: files, at: ago(min))) }
    private static func agent(_ text: String, _ min: Double, grows: Bool = false) -> Item { .agent(Said(id: next(), text: text, grows: grows, at: ago(min))) }
    private static func work(_ steps: [String], _ seconds: Double, _ min: Double) -> Item { .work(Work(id: next(), steps: steps, seconds: seconds, at: ago(min))) }
    private static func shown(_ view: String, _ show: String, _ min: Double, _ note: String? = nil, pictures: [String] = [], picture: String? = nil, seconds: Double? = nil) -> Item {
        .shown(Shown(id: next(), view: view, show: show, pictures: pictures, picture: picture, seconds: seconds, note: note, at: ago(min)))
    }

    private static func machine(_ name: String, _ system: String, _ graphics: String) -> Item {
        let places = system.hasPrefix("Windows") ? [Instance(id: "claudeAgent", name: "Claude", place: "Windows"), Instance(id: "codex", name: "Codex", place: "Windows"), Instance(id: "wsl:Ubuntu/claudeAgent", name: "Claude", place: "WSL (Ubuntu)")]
            : [Instance(id: "claudeAgent", name: "Claude"), Instance(id: "codex", name: "Codex")]
        return .machine(Machine(id: "machine", name: name, system: system, graphics: graphics, agents: ["Claude", "Codex"], instances: places))
    }

    private static func projects(_ computer: String) -> [Item] {
        computer == studio
            ? [.project(Project(id: "acme", title: "Acme", last: ago(300))), .project(Project(id: "shop", title: "shop", last: ago(5760)))]
            : [.project(Project(id: "garden", title: "Garden book", last: ago(1500)))]
    }

    private static let stills = ["frame-00-at-1.2s", "frame-01-at-3.3s", "frame-02-at-5.2s", "frame-03-at-6.6s", "frame-04-at-9s", "frame-05-at-11.2s"].map { "boards/stills/\($0).png" }

    private static func round(_ k: Int, _ min: Double, _ look: String? = nil, _ you: You? = nil) -> Round {
        Round(version: "film-v00\(k).mp4@\(k)", show: "film-v00\(k).mp4", look: look, picture: stills[[2, 3, 4][k - 1]], seconds: 12, at: ago(min), worked: 240, you: you)
    }

    private static func film(_ status: Step.Status, _ rounds: [Round]) -> Step {
        Step(id: "film", label: "Film", status: status, ask: "approve", view: "video", show: rounds.last?.show, picture: rounds.last?.picture, worked: 1040, rounds: rounds)
    }

    private static func flow(_ project: String, _ tone: Tone, _ word: String, _ steps: [Step], from: String? = nil) -> Flow { Flow(id: "workflow", project: project, from: from, steps: steps, tone: tone, word: word) }

    private static func storyboard(_ status: Step.Status, _ look: String?, _ min: Double, _ you: You? = nil) -> Step {
        Step(id: "storyboard", label: "Storyboard", status: status, ask: "approve", view: "storyboard", show: "boards/stills/", pictures: stills, picture: stills[0], worked: 540,
             rounds: [Round(version: "boards/stills/@1", show: "boards/stills/", look: look, picture: stills[0], at: ago(min), worked: 540, you: you)])
    }

    // A film whose third draft waits
    private static let bee = flow("Bee dance", .yours, "Your turn", [
        Step(id: "storyline", label: "Storyline", status: .skipped, ask: "choose"),
        storyboard(.done, nil, 70, You(did: "approved", notes: 1, first: "More room between the sun and the words.", at: ago(64))),
        Step(id: "build", label: "Build", status: .done, worked: 480),
        Step(id: "check", label: "Check", status: .done, worked: 60),
        film(.waiting, [
            round(1, 48, nil, You(did: "notes", notes: 3, first: "I lose her when the meadow opens.", at: ago(40))),
            round(2, 31, "Is the meadow clearer now?", You(did: "notes", notes: 1, first: "The sun comes in too late.", at: ago(18))),
            round(3, 2, "Does she stay in the middle this time?"),
        ]),
    ], from: "hyperframes")

    // Six pictures wait
    private static let german = flow("Bee dance, German", .yours, "Your turn", [
        Step(id: "storyline", label: "Storyline", status: .done, worked: 200),
        storyboard(.waiting, "Do the six pictures tell it without the words?", 48),
        Step(id: "build", label: "Build", status: .todo), Step(id: "check", label: "Check", status: .todo),
        Step(id: "film", label: "Film", status: .todo, ask: "approve", view: "video"),
    ])

    // A text waits
    private static let harbor = flow("Harbor film", .yours, "Your turn", [
        Step(id: "script", label: "Script", status: .waiting, ask: "approve", view: "document", show: "SCRIPT.md", rounds: [Round(version: "SCRIPT.md@1", show: "SCRIPT.md", look: "Is the ending too quiet?", at: ago(12), worked: 320)]),
        Step(id: "voice", label: "Voice", status: .todo),
        Step(id: "film", label: "Film", status: .todo, ask: "approve", view: "video"),
    ])

    // One of three pictures is to be chosen
    private static let cover = flow("Garden book", .yours, "Your turn", [
        Step(id: "covers", label: "Covers", status: .waiting, ask: "choose", view: "images", show: "covers/", pictures: Array(stills[1...3]), picture: stills[1], rounds: [Round(version: "covers/@1", show: "covers/", look: "Which cover should it get?", picture: stills[1], at: ago(65), worked: 400)]),
        Step(id: "pages", label: "Pages", status: .todo),
    ])

    // Twenty-two steps in work, one of them with fourteen items
    private static func appify(_ tone: Tone, _ word: String) -> Flow {
        let before = ["Brief", "Pitch", "Storyline", "Characters", "Places", "Music", "Storyboard", "Animatic", "Voice", "First frames", "Looks", "Test shot"].enumerated().map { i, l in
            let asks = [1, 2, 6, 7].contains(i)
            // The run went on without them once
            let round = i == 6 ? Round(version: "\(l)@1", passed: Passed(why: "The calm one: it leaves room for the words", at: ago(200))) : Round(version: "\(l)@1", you: You(did: "approved"))
            return Step(id: "s\(i)", label: l, status: .done, ask: asks ? "approve" : nil, worked: 300, rounds: asks ? [round] : [])
        }
        let clips = (0..<14).map { i in
            Step(id: "c\(i)", label: "Clip \(i + 1)", status: i < 9 ? .done : i == 9 ? .doing : .todo, show: i < 9 ? "clips/clip-\(i + 1).mp4" : nil, picture: i < 9 ? "clips/clip-\(i + 1).mp4#t=\(i % 6 * 2 + 1)" : nil)
        }
        let after = [
            Step(id: "clips", label: "Clips", status: .doing, steps: clips, since: ago(22)), Step(id: "recordings", label: "Recordings", status: .todo),
            Step(id: "cut", label: "Rough cut", status: .todo, ask: "approve", view: "video"), Step(id: "e0", label: "Colour", status: .todo), Step(id: "e1", label: "Titles", status: .todo),
            Step(id: "e2", label: "Mix", status: .todo), Step(id: "master", label: "Film", status: .todo, ask: "approve", view: "video"), Step(id: "post", label: "Post", status: .todo),
        ]
        return flow("Appify launch", tone, word, before + after)
    }

    private static let done: Flow = {
        var f = german
        for i in f.steps.indices { f.steps[i].status = .done }
        f.steps[1].rounds[0].you = You(did: "approved", at: ago(200))
        f.steps[4] = film(.done, [round(1, 130, nil, You(did: "approved", at: ago(125)))])
        (f.project, f.tone, f.word) = ("Low Water", .over, "Done")
        return f
    }()

    private static let title = Question(id: "q1", chat: "harbor-title", title: "Title", words: "Which title should I set on the poster?", choices: [
        Choice(id: "a", label: "Low Water"), Choice(id: "b", label: "The Last Ferry"), Choice(id: "c", label: "Slack Tide", about: "The one I would take"),
    ], own_words: true, at: ago(9))
    private static let sizes = Question(id: "q3", chat: "poster", title: "Sizes", words: "Which sizes do you need?", choices: [Choice(id: "1", label: "A2"), Choice(id: "2", label: "A3"), Choice(id: "3", label: "Square for posts")], several: true, more: [
        Question(id: "q3b", words: "Who prints it?", choices: [Choice(id: "shop", label: "The shop around the corner")], own_words: true),
    ], at: ago(27))
    private static let secret = Question(id: "q4", chat: "printer", title: "Password", words: "What is the password of your printer's account?", own_words: true, secret: true, at: ago(33))
    private static let ffmpeg = Question(id: "p1", chat: "summer", title: "Install a program", words: "I'd like to install FFmpeg to join the clips.", detail: "winget install ffmpeg", choices: [
        Choice(id: "accept", label: "Allow"), Choice(id: "acceptForSession", label: "Allow for this chat"), Choice(id: "decline", label: "Don't allow"),
    ], at: ago(14))

    private static let studioTalks: [Talk] = [
        Talk(chat: Chat(id: "bee", title: "Bee dance", agent: "Claude", state: .waiting, since: ago(2), last: ago(2), workflow: bee), items: [
            person("Make a short film about how a bee tells the others where the flowers are. No voice, about twelve seconds. The meadow looks like this.", 90, files: [stills[1]]),
            work(["Read the workflow", "Wrote the storyboard", "Drew 6 stills"], 540, 72),
            agent("The storyboard is ready: six pictures, one sentence each. The one thing I'm unsure about is frame 4, where the comb turns into the meadow **under** her. If that turn is clear, the whole film is.", 70),
            shown("images", stills[3], 70, "Frame 4, and what comes after it.", pictures: [stills[3], stills[4]], picture: stills[3]),
            person("I like it. More room between the sun and the words.", 64),
            work(["Wrote 5 scenes", "Made the sound", "Checked every frame", "Rendered the film"], 760, 49),
            agent("Draft 1 is done, 12 seconds.", 48),
            person("3 notes on Draft 1", 40),
            work(["Read your 3 notes", "Changed the meadow scene", "Rendered the film"], 280, 31),
            agent("Draft 2 is ready.", 31),
            person("1 note on Draft 2", 18),
            shown("video", "film-v003.mp4#t=6.6", 3, "The meadow opens here.", picture: "film-v003.mp4#t=6.6", seconds: 12),
            agent("Draft 3 is ready. What changed:\n\n- The meadow opens from the bee and not from the left, so she never leaves the middle.\n- She stays still for **0.4 s** before it begins.\n- The word “sun” comes in with the sun.\n\nThe sound is the same as in Draft 1.", 2),
        ], waits: .step(StepWaits(id: "bee/film", chat: "bee", title: "Bee dance", step: "film", workflow: bee, picture: stills[4], seconds: 12, at: ago(2)))),
        Talk(chat: Chat(id: "appify", title: "Appify launch", agent: "Claude", state: .working, doing: "Rendering clip 10", since: ago(22), last: ago(0.4), workflow: appify(.agent, "Working")), items: [
            person("Run the launch film for Appify.", 300), work(["Made clips 1 to 9"], 1320, 1),
            agent("Clip 10 is in work. Clip 7 needed a second try because the phone had six fingers on it.", 1),
        ]),
        Talk(chat: Chat(id: "bee-de", title: "Bee dance, German", agent: "Codex", state: .waiting, since: ago(48), last: ago(48), workflow: german), items: [
            person("The same film for German schools, please.", 70), work(["Read the film's project", "Translated the six sentences"], 200, 60),
            agent("I've put the German sentences into the six pictures. Three of them are longer than the English ones, so I'd like you to look before I build it.", 48),
        ], waits: .step(StepWaits(id: "bee-de/storyboard", chat: "bee-de", title: "Bee dance, German", step: "storyboard", workflow: german, picture: stills[0], at: ago(48)))),
        Talk(chat: Chat(id: "harbor", title: "Harbor film", agent: "Claude", state: .waiting, since: ago(12), last: ago(12), workflow: harbor), items: [
            person("Write the script for the harbor film first.", 30), agent("The script is ready, a page and a half.", 12),
        ], waits: .step(StepWaits(id: "harbor/script", chat: "harbor", title: "Harbor film", step: "script", workflow: harbor, at: ago(12)))),
        Talk(chat: Chat(id: "harbor-title", title: "Title ideas for the harbor film", agent: "Claude", state: .waiting, asks: .question, since: ago(9), last: ago(9)), items: [
            person("We need a title for the harbor film. Short, and it has to work on a poster.", 12),
            agent("Here are three that fit on one line:\n\n1. **Low Water**\n2. **The Last Ferry**\n3. **Slack Tide**\n\n“Slack tide” is the moment when the water stands still between the tides, which is also what the film is about.", 10),
            .question(title),
        ], waits: .question(title)),
        Talk(chat: Chat(id: "summer", title: "Summer promo", agent: "Claude", state: .waiting, asks: .permission, since: ago(14), last: ago(14), project: "acme"), items: [
            person("Start with the beach scene.", 320), agent("The beach scene is in. The next one needs the clips joined.", 15), .permission(ffmpeg),
        ], waits: .permission(ffmpeg)),
        Talk(chat: Chat(id: "poster", title: "Poster colours", agent: "Codex", state: .waiting, asks: .question, since: ago(27), last: ago(27)), items: [
            person("Which two colours carry the poster?", 60), shown("document", "STORYBOARD.md", 55, "The storyboard, with the colours of every picture"),
            agent("Deep blue and the warm yellow of the lamps. Everything else can be a tint of those two.", 50), .question(sizes),
        ], waits: .question(sizes)),
        Talk(chat: Chat(id: "printer", title: "Print the poster", agent: "Codex", state: .waiting, asks: .question, since: ago(33), last: ago(33)), items: [person("Send the poster to the printer.", 35), .question(secret)], waits: .question(secret)),
        Talk(chat: Chat(id: "subway", title: "Subway loop", agent: "Claude", state: .stopped, why: "It lost its connection", since: ago(25), last: ago(25), workflow: appify(.broke, "Stopped")), items: [
            person("The launch film once more, for the subway screens.", 200), agent("I'm at clip 10.", 26),
        ], waits: .stopped(Rest(id: "subway/stopped", chat: "subway", title: "Subway loop", words: "It lost its connection", workflow: appify(.broke, "Stopped"), at: ago(25)))),
        Talk(chat: Chat(id: "rain", title: "Sound of rain on a tent", agent: "Claude", state: .waiting, since: ago(38), last: ago(38), pinned: true), items: [
            person("What does rain on a tent sound like up close?", 4400), agent("Short, dry taps, each with a little ring after it, because the cloth is stretched.", 4390),
        ], waits: .plan(Rest(id: "rain/plan", chat: "rain", title: "Sound of rain on a tent", words: "Record it under the real tent", at: ago(38)))),
        Talk(chat: Chat(id: "frames", title: "Frames from Figma", agent: "Claude", state: .waiting, since: ago(41), last: ago(41)), items: [person("Take the 14 frames over from Figma.", 42)],
             waits: .card(Card(id: "card:offer-7c1", chat: "frames", title: "Frames from Figma", offer: "offer-7c1", card: .tool, words: "The agent needs Figma", line: "To read the 14 frames & notes", at: ago(41)))),
        Talk(chat: Chat(id: "low-water", title: "Low Water", agent: "Claude", state: .idle, last: ago(125), workflow: done), items: [agent("The finished film is in your project's folder.", 125)],
             waits: .finished(Rest(id: "low-water/finished", chat: "low-water", title: "Low Water", workflow: done, at: ago(125)))),
        Talk(chat: Chat(id: "spring", title: "Spring promo", agent: "Claude", state: .idle, last: ago(1560), project: "acme"), items: [person("Ideas for the spring promo?", 1600), agent("Three directions, each with one picture in mind.", 1590)]),
        Talk(chat: Chat(id: "shop1", title: "Checkout on small screens", agent: "Codex", state: .idle, last: ago(5760), project: "shop"), items: [
            person("The pay button is under the keyboard on small phones.", 5800), agent("Fixed: the form now scrolls the button into view.", 5780),
            shown("browser", "http://localhost:5173/", 5779, "The form with the button in view"), shown("browser", "https://web.dev/articles/viewport", 5778),
            .notice(Said(id: next(), text: "Codex's usage limit was reached and has opened again.", at: ago(5770))),
        ]),
    ]

    private static let studioInbox: [Item] = [
        post("goes", .goes, "Goes out at 5:10 PM to YouTube and TikTok", "It goes out by itself unless you stop it", 6),
        post("waits", .waits, "The post waits for you", "It didn't go out by itself: you approved nothing in it", 52),
        post("failed", .failed, "The post didn't go out", "YouTube: The film is too long. Retry it on the Publish page", 58),
        .run(Run(id: "run:s1", schedule: "s1", title: "Morning numbers", tool: "linear", words: "Linear needs a sign-in", line: "The work starts by itself as soon as its tools are ready", at: ago(62))),
    ]

    private static func post(_ id: String, _ stands: Post.Stands, _ words: String, _ line: String, _ min: Double) -> Item {
        .post(Post(id: "post:\(id)", chat: "spring", title: "Spring promo", post: "p-\(id)", stands: stands, words: words, line: line, picture: stills[3], at: ago(min)))
    }

    private static let review = Item.asked(Asked(id: "r1", topic: "agent.review", deadline_ms: milliseconds() + 3600e3, msg: Review(v: 1, thread_id: "bee", path: "STORYBOARD.md", why: "Do the six pictures tell it?", evidence: ["The third one has no words."], images: [stills[0], stills[1]], card: "review-1")))

    private static let laptopTalks: [Talk] = [
        Talk(chat: Chat(id: "cover", title: "A cover for the garden book", agent: "Codex", state: .waiting, since: ago(65), last: ago(65), project: "garden", workflow: cover), items: [
            person("Make three covers for the garden book.", 100), agent("Three covers, from quiet to loud.", 65),
        ], waits: .step(StepWaits(id: "cover/covers", chat: "cover", title: "A cover for the garden book", step: "covers", workflow: cover, picture: stills[1], at: ago(65)))),
        Talk(chat: Chat(id: "index", title: "The book's index", agent: "Claude", state: .paused, why: "The app was closed while it worked", since: ago(49), last: ago(49), project: "garden"), items: [person("Make the index.", 60), work(["Read 12 chapters"], 480, 50)],
             waits: .paused(Rest(id: "index/paused", chat: "index", title: "The book's index", words: "The app was closed while it worked", at: ago(49)))),
    ]
    private static let laptopInbox: [Item] = []

    private static let files: [Item] = [
        .root(Root(id: "r1", path: "C:\\Users\\me\\shop", project: "shop")), .root(Root(id: "r2", path: "C:\\Users\\me\\Acme", project: "acme")),
        .file(FileEntry(id: "C:\\Users\\me\\shop\\README.md", size: 1200)), .file(FileEntry(id: "C:\\Users\\me\\shop\\src\\pay button.ts", size: 2300)), .file(FileEntry(id: "C:\\Users\\me\\shop\\src\\form.css", size: 940)),
        .file(FileEntry(id: "C:\\Users\\me\\Acme\\spring.mp4", size: 48_200_000)), .file(FileEntry(id: "C:\\Users\\me\\Acme\\logo.png", size: 88_000)), .file(FileEntry(id: "C:\\Users\\me\\notes.md", size: 40)),
    ]

    private static let workflows: [Workflow] = [
        Workflow(id: "built-in:hyperframes", title: "HyperFrames film", about: "A short film made of drawn scenes, with sound.", steps: plan(bee.steps)),
        Workflow(id: "own:promo", title: "Promo video", about: "From the idea to the finished promo, with clips, voice and music.", own: true, steps: plan(appify(.fresh, "").steps)),
    ]
    private static func plan(_ steps: [Step]) -> [Step] { steps.map { Step(id: $0.id, label: $0.label, status: .todo, ask: $0.ask, view: $0.view) } }

    // ---------- what stands for its files ----------

    /// A plain picture in the app's colours, one for each name, as the stand-in draws them; and a text
    private static func drawn(_ path: String) -> Data? {
        if Kinds.isText(path) { return Data(text.utf8) }
        let k = path.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let (ground, sun) = [(0xA8A63E, 0xF27B1F), (0xF2B632, 0x352A1E), (0xF6D9A0, 0xB5503A)][k % 3]
        func colour(_ rgb: Int, _ alpha: Double = 1) -> CGColor { CGColor(srgbRed: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255, alpha: alpha) }
        guard let c = CGContext(data: nil, width: 960, height: 540, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.setFillColor(colour(ground))
        c.fill(CGRect(x: 0, y: 0, width: 960, height: 540))
        c.setFillColor(colour(sun))
        c.fillEllipse(in: CGRect(x: 175 + k % 7 * 65, y: 275, width: 150, height: 150))
        c.setFillColor(colour(sun, 0.35))
        c.move(to: CGPoint(x: 0, y: 110))
        c.addQuadCurve(to: CGPoint(x: 480, y: 110), control: CGPoint(x: 240, y: 190))
        c.addQuadCurve(to: CGPoint(x: 960, y: 110), control: CGPoint(x: 720, y: 30))
        c.addLines(between: [CGPoint(x: 960, y: 110), CGPoint(x: 960, y: 0), CGPoint(x: 0, y: 0)])
        c.fillPath()
        let out = NSMutableData()
        guard let picture = c.makeImage(), let to = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(to, picture, nil)
        return CGImageDestinationFinalize(to) ? out as Data : nil
    }

    private static let text = """
    # Low water

    The harbor at five in the morning. Nobody is there but the gulls.

    ## What we see

    1. The ferry lies on the mud and leans a little.
    2. A light goes on in the ticket office.
    3. The water comes back, first as a line, then all at once.

    > "It always comes back. You only have to be up early enough."

    | Picture | Seconds | Sound |
    | --- | --- | --- |
    | The mud | 4 | Gulls |
    | The light | 3 | A switch |
    | The water | 5 | Nothing |

    The last word is **morning**, and it stands alone.
    """
}

extension Phone {
    fileprivate func pretend(_ mine: Joined, away: [String: Date]) { enter(mine, away) }
    fileprivate func show(_ what: Watched, _ computer: String, _ items: [Item]) { topic(what, computer).show(items) }
    fileprivate func show(chat id: String, _ items: [Item]) { topic(chat: id).show(items) }
    fileprivate func give(_ computer: String, _ projects: [Project], _ workflows: [Workflow]) {
        let ok: JSON = ["projects": JSON(encoding: projects), "workflows": JSON(encoding: workflows)]
        take(Far.given(computer, "project.list", ok)["projects"]!, .projects, computer)
        take(Far.given(computer, "workflow.list", ok)["workflows"]!, .workflows, computer)
    }
}
#endif
