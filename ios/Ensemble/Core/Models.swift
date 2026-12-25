import Foundation

// What the computers show, field by field as in phone/messages.js (`crates/agent-api/src/remote.rs`). Words are words, a number is a number:
// `Messages.swift` takes each out of a message, and what isn't of its kind isn't there. Ids are `DEVICE/ID` (Far.swift). Times stay the words
// they came as; `date(_:)` reads them.

nonisolated struct You: Codable, Hashable, Sendable {
    /// `approved`, `notes`, `chose`, `answered`, `wrote`
    var did = ""
    var notes: Int?
    var first: String?
    var at: String?
}

/// Nobody asked the person about a draft: the run went on. Never said as an approval
nonisolated struct Passed: Codable, Hashable, Sendable {
    /// What the agent chose and why, when it said so
    var why: String?
    var at: String?
}

nonisolated struct Round: Codable, Hashable, Sendable {
    var version = ""
    var show: String?
    var look: String?
    var picture: String?
    var seconds: Double?
    var at: String?
    var worked: Double?
    var you: You?
    var passed: Passed?
}

nonisolated struct Step: Codable, Hashable, Sendable, Identifiable {
    nonisolated enum Status: String, Codable, Sendable { case none = "", todo, doing, waiting, done, skipped }

    var id: String
    var label = ""
    var status = Status.none
    /// `approve`, `choose`, `answer`, `review`, `do`, `stop`
    var ask: String?
    var questions: Int?
    var by: String?
    var beside = false
    var steps: [Step] = []
    /// `video`, `storyboard`, `images`, `document`, `canvas`, `browser`
    var view: String?
    var show: String?
    var pictures: [String] = []
    var picture: String?
    var since: String?
    var worked: Double?
    var rounds: [Round] = []
}

/// Whose turn it is, for the chip
nonisolated enum Tone: String, Codable, Sendable { case yours, agent, broke, held, unsure, over, fresh }

/// A chat's workflow. `tone` and `word`: the chip of the window's card for this chat; `bad`: why its file can't be read, `written`: when its steps
/// were; `from`: the workflow it was started from, a `Workflow` whose id is it after `own:` or `built-in:`.
nonisolated struct Flow: Codable, Hashable, Sendable {
    var id: String?
    var project = ""
    var from: String?
    var steps: [Step] = []
    var tone: Tone?
    var word: String?
    var bad: String?
    var written: String?
}

nonisolated struct Choice: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var label = ""
    var about: String?
}

/// An agent's question, or whether it may do something (`Item.permission`). `more`: others that belong to it.
nonisolated struct Question: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var chat: String?
    var title: String?
    var words = ""
    var detail: String?
    var choices: [Choice] = []
    var several = false
    var own_words = false
    var secret = false
    var more: [Question] = []
    var answered: String?
    var workflow: Flow?
    var at: String?

    var isOpen: Bool { answered == nil || answered == "" }
}

/// What the person, the agent or the computer said
nonisolated struct Said: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var text = ""
    var files: [String] = []
    /// More letters are on their way
    var grows = false
    var at = ""
}

/// In `chats` without its folder, in `project.list`'s answer with it. Its id may be a workflow's folder.
nonisolated struct Project: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var title = ""
    var folder: String?
    var pinned = false
    var last = ""
}

/// One of a computer's agents where it runs: `id` is what `chat.new` takes as its `agent`, `place` says Windows or WSL
nonisolated struct Instance: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name = ""
    var place = ""
}

/// An agent that broke off, one whose computer's app was closed while it worked, a plan to read, or a workflow that is finished
nonisolated struct Rest: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var chat: String
    var title = ""
    var words = ""
    var workflow: Flow?
    var at = ""
}

/// A step that waits for the person
nonisolated struct StepWaits: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var chat: String
    var title = ""
    var step = ""
    var workflow: Flow?
    var picture: String?
    var seconds: Double?
    var at = ""
}

/// A card in the chat: the agent lacks a tool, asks for a yes or a no, or has something to look at. `line`: why
nonisolated struct Card: Codable, Hashable, Sendable, Identifiable {
    nonisolated enum Which: String, Codable, Sendable { case tool, question, checks, review }

    var id: String
    var chat: String
    var title = ""
    var offer = ""
    var card = Which.question
    var words = ""
    var line = ""
    var workflow: Flow?
    var at = ""
}

/// The post a workflow's run left: it goes out by itself, waits for the person to send it, or didn't get out. `post`: its id for `publish.cancel`
nonisolated struct Post: Codable, Hashable, Sendable, Identifiable {
    nonisolated enum Stands: String, Codable, Sendable { case goes, waits, failed }

    var id: String
    var chat: String
    var title = ""
    var post = ""
    var stands = Stands.waits
    var words = ""
    var line = ""
    var picture: String?
    var at = ""
}

/// A run of a schedule that waits for a tool before it begins, so it has no chat. `title`: the schedule's name; `tool`: its id
nonisolated struct Run: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var schedule = ""
    var title = ""
    var tool = ""
    var words = ""
    var line = ""
    var at = ""
}

nonisolated struct Chat: Codable, Hashable, Sendable, Identifiable {
    nonisolated enum State: String, Codable, Sendable { case idle, working, waiting, stopped, paused }
    nonisolated enum Asks: String, Codable, Sendable { case question, permission }

    var id: String
    var title = ""
    var agent = ""
    var state = State.idle
    /// What the agent does now
    var doing: String?
    var why: String?
    /// What waits in the chat itself
    var asks: Asks?
    var since: String?
    var last = ""
    var project: String?
    var pinned = false
    var settled = false
    var snoozed: String?
    var workflow: Flow?
}

/// What the agent did, one line each
nonisolated struct Work: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var steps: [String] = []
    var seconds: Double?
    var at = ""
}

/// What an agent puts in front of the person in the middle of its work
nonisolated struct Shown: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var view = ""
    var show = ""
    var pictures: [String] = []
    var picture: String?
    var seconds: Double?
    var note: String?
    var at = ""
}

/// A computer. Its programs, its other devices and its free space aren't shown here, so they don't stay on the phone either
nonisolated struct Machine: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name = ""
    var system = ""
    var graphics: String?
    var agents: [String] = []
    var instances: [Instance] = []
}

nonisolated struct Review: Codable, Hashable, Sendable {
    var v: Int?
    var thread_id: String?
    var path: String
    var why = ""
    var evidence: [String] = []
    var deadline_ms: Double?
    var images: [String] = []
    var pages: [String] = []
    var card = ""
}

/// A review an agent waits on. What else the core asks is a window's, and isn't taken.
nonisolated struct Asked: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var topic: String
    var deadline_ms: Double
    var msg: Review
}

/// A file of the computer's: its id is its path
nonisolated struct FileEntry: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var size: Double
}

/// How files are reached: a project's folder or a chat's
nonisolated struct Root: Codable, Hashable, Sendable, Identifiable {
    nonisolated enum How: String, Codable, Sendable { case folder, pictures, file }

    var id: String
    var path: String
    var how = How.folder
    var project: String?
    var chat: String?
}

/// Everything the computers show is a list of these, each with an id.
nonisolated enum Item: Hashable, Sendable, Identifiable {
    // In the inbox, a question and a permission also in a chat
    case step(StepWaits), question(Question), permission(Question), stopped(Rest), paused(Rest), plan(Rest), finished(Rest), card(Card), post(Post), run(Run)
    // In the chats
    case project(Project), chat(Chat)
    // In a chat
    case workflow(Flow), person(Said), agent(Said), notice(Said), work(Work), shown(Shown)
    case machine(Machine)
    case asked(Asked)
    // Among the files
    case file(FileEntry), root(Root)
}

/// What a watch holds. `earlier`: how many items of a long chat were left out at its beginning
nonisolated struct Things: Codable, Hashable, Sendable {
    var items: [Item] = []
    var earlier: Int?
}

/// A workflow to run (`workflow.list`)
nonisolated struct Workflow: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var title = ""
    var about: String?
    var own = false
    var pinned = false
    var steps: [Step] = []
}

/// A thing of the Inbox as its card shows it: what came from the computer, and what it means here (`status`). `chat` is missing only for a `run`.
nonisolated struct InboxItem: Hashable, Sendable, Identifiable {
    nonisolated enum Kind: String, Sendable { case step, question, permission, stopped, paused, plan, finished, post, card, run }

    var id: String
    var kind: Kind
    var chat: String?
    var title = ""
    var at = ""
    var workflow: Flow?
    /// The step it is about, or the last thing a finished workflow made
    var step: Step?
    /// Of a step or a post
    var picture: String?
    var seconds: Double?
    /// Of a post: how it stands, and its id for `publish.cancel`
    var stands: Post.Stands?
    var post: String?
    /// Of a card: what `asks` has it by
    var offer: String?
    /// Of a question or a permission, so that it can be answered where it stands
    var question: Question?
    var status: Status
}

/// A note on a step that waits. `at`: the second in the film; `place`: the thing and the spot or line in it; `of`: the draft it was written on, which
/// is shown by `show` and called `draft`; `pic`: a small picture of what it is about.
nonisolated struct Note: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var words = ""
    var at: Double?
    var place: String?
    var of: String?
    var show: String?
    var draft: String?
    var quote: String?
    /// While it is written: it is one of the list, being changed
    var old: Bool?
}

/// A file in a project's folder. `path`: as its computer has it, for `Files`; `rel`: from the folder, with `/`
nonisolated struct ProjectFile: Hashable, Sendable, Identifiable {
    var path: String
    var size: Double
    var rel: String
    var id: String { path }
}

/// Why something asked for didn't happen: `stale`, `not_allowed`, `gone`, `unknown`, `failed`, or here `away` (its computer isn't there) and
/// `lost` (the connection broke off before the answer). `words`: the computer's own.
nonisolated struct Refused: Error, Codable, Hashable, Sendable {
    var code: String
    var words = ""
}
