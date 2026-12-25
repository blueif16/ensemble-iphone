import Foundation

/// What the product is called, for the whole app. The one place it comes from is crates/agent-api/src/names.rs.
nonisolated let PRODUCT = "Ensemble"
nonisolated let VERSION = "0.1"

/// Every word the app shows, unchanged from the page (phone/words.js), but for `openSettings` and the ones marked "the app's own": they said what only a
/// page in a browser can do. Where the desktop app has a word for the same thing, it is that one (workflow-status-design.md §2 and
/// crates/agg-view/src/steps/words.rs). File names, commands and ids are never shown.
/// `name`: a computer's, where there are several; empty when there is only one, "your computer".
nonisolated enum W {
    /// What a person calls the thing in their hand, which the page always calls a phone
    static let device: String = {
        var its = utsname()
        uname(&its)
        return device(model: ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? withUnsafeBytes(of: its.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) })
    }()
    /// By its model: "iPad15,7"
    static func device(model: String) -> String { model.hasPrefix("iPad") ? "iPad" : "phone" }

    // the two places and what is in them
    static let inbox = "Inbox"
    static let chats = "Chats"
    static let newChat = "New chat"
    static let back = "Back"
    static let more = "More"
    static let close = "Close"
    static let cancel = "Cancel"
    static func waits(_ k: Int) -> String {
        k == 0 ? "Nothing waits for you" : k == 1 ? "One thing waits for you" : "\(many(k)) things wait for you"
    }
    private static func many(_ k: Int) -> String { (2...9).contains(k) ? ["Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"][k - 2] : "\(k)" }
    static let calm = "When an agent needs you, you'll find it here."
    // in two lines: that it is the next, and what
    static let nextForYou = "Next for you:"
    static func nextIn(_ what: String, _ chat: String) -> String { "\(what) in \(chat)" }
    static func calmNext(_ what: String, _ chat: String) -> String { "\(nextForYou) \(nextIn(what, chat))" }
    static let yourTurn = "Your turn"
    static let stopped = "Stopped"
    static let finished = "Done"
    static let working = "Working"
    // in the pill, and over the list that it opens
    static func atWork(_ k: Int) -> String { "\(many(k)) agents at work" } // the app's own
    static let isAtWork = "At work" // the app's own

    // a workflow's status, the app's words
    static let watch = "Watch"
    static let look = "Look"
    static let read = "Read"
    static let open = "Open"
    static let approve = "Approve"
    static let choose = "Choose one"
    static let answer = "Answer"
    static let carryOn = "Continue"
    static func ready(_ what: String) -> String { "\(what) is ready for you" }
    static let approveOrNotes = "Approve it or send notes"
    static let pickOne = "Pick one and the agent goes on with it"
    static let question = "The agent has a question"
    static let permission = "The agent needs your permission"
    static func agentAtWork(_ min: String) -> String { min.isEmpty ? "The agent is working" : "The agent is working, \(min)" }
    static func thenYou(_ stop: String) -> String { "Then you: \(stop)" }
    static let approvedSoon = "Approved, the agent goes on"
    static func notesSoon(_ k: Int) -> String { "\(n(k, "note")) sent, the agent goes on" }
    static let answeredSoon = "Sent, the agent goes on"
    static func workingOn(_ k: Int) -> String { k == 0 ? "Working on your notes" : "Working on your \(n(k, "note"))" }
    static func stoppedDuring(_ step: String) -> String { "The agent stopped during \(step)" }
    static func pausedDuring(_ step: String) -> String { "\(step) is paused" }
    static func notFinished(_ step: String) -> String { "\(step) isn't finished" }
    static let endedTurn = "The agent has ended its turn"
    static func comesNext(_ step: String) -> String { "\(step) comes next" }
    static let waitsForGo = "The agent waits for you to say go"
    static func isFinished(_ what: String) -> String { "\(what) is done" }
    static let everyStepDone = "Every step is done"
    static func draft(_ k: Int, _ film: Bool) -> String { "\(film ? "Draft" : "Version") \(k)" }
    static let stoppedSays = "You stopped before this was done. Find out what went wrong, fix it, and go on where you stopped."
    static let continueSays = "Continue where you stopped."
    static let goSays = "Go on with the next step."
    static let allSteps = "All steps"
    static func stepsDone(_ k: Int) -> String { "\(n(k, "step")) are done" } // the app's own
    static let show = "Show" // the app's own
    static let skipped = "Skipped"
    static let stepDone = "Done"
    static let withYou = "With you"
    // WKC1: what the person does at a step, for its mark (words.rs, `human`)
    static let human = ["approve": "You approve it", "choose": "You choose one", "review": "You review it", "do": "You do it", "stop": "It stops for you"]
    // A step that went on without them, never said as an approval (words.rs, `passed`)
    static func notAsked(_ why: String?) -> String { "You weren't asked\(said(why).map { ". The agent chose: \($0)" } ?? "")" }
    static func questionsFor(_ k: Int?) -> String { (k ?? 0) == 0 ? "Questions for you" : "\(n(k!, "question")) for you" }
    // "2 drafts", "1 version": how many a finished step went through (words.rs, `rounds`)
    static func rounds(_ k: Int, _ film: Bool) -> String { n(k, film ? "draft" : "version") }
    static let stepNotFinished = "Not finished"
    static let stepComesNext = "Comes next"
    // the chip's words (crates/agent-api/src/workflow/words.rs, WKB1): what the person does now, else what goes on
    static let allow = "Allow"
    static let notBegun = "Not started"
    static let paused = "Paused"
    static let fileError = "File error"
    static func youPaused(_ ago: String) -> String { "You paused it \(ago)" }
    // the workflow's file can't be read
    static let badSteps = "The steps can't be read"
    static func stepsFrom(_ clock: String) -> String { "These steps are from \(clock)" }
    static let badSince = "The workflow's file has an error since then"
    static let badFromStart = "The workflow's file has an error"
    static let fix = "Fix it"
    static let fixSays = "The workflow's file, progress.json, has an error. Fix it, so that I can see the steps again."
    // the Inbox's plan
    static let plan = "The plan is ready for you"
    // the Inbox's posts
    static let publish = "Publish"
    static let notOut = "Failed"
    static let openChat = "Open chat"
    static func stopNeeds(_ name: String) -> String { "This needs the connection. Press Stop again when \(your(name)) is back." }
    // a run of steps folded into one, in the reel
    static let made = "Made"
    static let toCome = "To come"

    // the step that waits
    static let writeNote = "Write a note"
    static let noteHere = "What should change here?"
    static let noteWhole = "What should change?"
    static let tapWhere = "Tap the picture to show where"
    static let addNote = "Add note"
    static let save = "Save"
    static let remove = "Remove"
    static let yourNotes = "Your notes"
    static func notSent(_ k: Int) -> String { "\(n(k, "note")) not sent yet" }
    static func sendNotes(_ k: Int) -> String { "Send \(n(k, "note"))" }
    // saying it instead of typing it, a note or a message: all of it the app's own. `l` is a language in its own words
    static let speak = "Speak a note"
    static let speakHere = "Speak"
    static let speakHow = "Hold it while you talk, or press once to begin and once more when you're done."
    static let listening = "Listening"
    static let holdOnce = "Hold it and say what should change. The film goes on."
    static let holdPicture = "Hold it and say what should change."
    static let holdHere = "Hold it and talk. Your words are written down."
    static let slideOff = "Slide off to remove it"
    static let letGo = "Let go to remove it"
    static let pressAgain = "Press again when you're done"
    static func noteAt(_ clock: String) -> String { "Note at \(clock)" }
    static func noteOn(_ picture: String) -> String { "Note on \(picture)" }
    static let removed = "Removed"
    static let nothingHeard = "Nothing was heard. Hold it while you talk."
    static let heardNothing = "Nothing was heard."
    static let notHeard = "The microphone stopped, and nothing was written down. Hold it and say it again."
    static let brokeOff = "The microphone stopped before you were done. Look over what was written down."
    static func getting(_ l: String) -> String { "Getting \(l) ready" }
    static func cantGet(_ l: String) -> String { "\(l) has to be loaded once, and this \(device) has no connection." }
    static func didntGet(_ l: String) -> String { "\(l) couldn't be loaded. Hold the button again in a moment." }
    static func cantWrite(_ l: String) -> String { "This \(device) can't write down \(l) yet. Add another language you speak in Settings, under Language & Region, or type instead." }
    static let micOff = "The microphone is off for \(PRODUCT)"
    static let micOffBody = "Turn it on in Settings, and you can say your notes while the film goes on, or a message instead of typing it."
    static let typeIt = "Type instead"
    static let youSpeak = "You speak"
    static let youSpeakBody = "What you say to \(PRODUCT) is written down in this language."
    // on a draft that was answered
    static let youApproved = "You approved it" // the app's own
    static func youSent(_ k: Int) -> String { "You sent \(n(k, "note"))" } // the app's own
    static func lastTime(_ draft: String, _ k: Int) -> String { "Your \(n(k, "note")) on \(draft)" }
    static let play = "Play"
    static let pause = "Pause"
    static let sound = "Sound"
    static let mute = "Mute"
    static let full = "Full screen"
    static let `where` = "Place in the film"
    static func ofMany(_ i: Int, _ k: Int) -> String { "\(i) of \(k)" }
    // one of several, before a note on it
    static func pictureNo(_ i: Int) -> String { "\(noPicture) \(i)" } // the app's own
    // behind the second where a film stands: how long it is
    static func of(_ whole: String) -> String { "of \(whole)" } // the app's own
    static let cantPlay = "This film can't be played here."
    static let tryAgain = "Try again"
    static func notHere(_ name: String) -> String { "This can only be opened on \(your(name)) for now." }
    static let oneMoment = "One moment"
    static func filmNeedsConnection(_ name: String) -> String { "The film loads when \(your(name)) is back." }
    static let pictureNeedsConnection = "The picture loads when your computer is back."
    static func textNeedsConnection(_ name: String) -> String { "The text loads when \(your(name)) is back." }
    static let textNotRead = "This text can't be read here."

    // a newer draft came in meanwhile
    static func newerWatch(_ d: String) -> String { "\(d) has come in" }
    static func newerApproval(_ old: String, _ name: String) -> String { "Your approval was for \(old), so \(your(name)) didn't take it. Have a look at this one." }
    static func newerNotes(_ old: String, _ k: Int) -> String {
        "Your \(n(k, "note")) \(k == 1 ? "is" : "are") about \(old) and \(k == 1 ? "wasn't" : "weren't") sent. Look at this one, then keep what still holds."
    }
    static func from(_ old: String) -> String { "from \(old)" }
    static func newerWhile(_ old: String, _ k: Int) -> String {
        "You're still looking at \(old).\(k == 0 ? "" : " Your \(n(k, "note")) \(k == 1 ? "comes" : "come") along.")"
    }
    static let noLonger = "This step no longer waits for you. Your notes are still here."
    static let gotIt = "Got it"
    static let thisOne = "This one"
    static func backTo(_ d: String) -> String { "Back to \(d)" }
    static func keptNotes(_ k: Int) -> String { "\(n(k, "note")) kept on this \(device)" }
    static let keptApproval = "Your approval is kept on this \(device)"
    static let keptChoice = "Your choice is kept on this \(device)"
    static let takeBack = "Take back"
    static func andMore(_ k: Int) -> String { "and \(k) more" }

    // a chat
    static let chat = "Chat"
    static let ask = "Ask anything"
    static let message = "Message"
    static let send = "Send"
    static let stop = "Stop"
    static let stopping = "Stopping…"
    static let thinking = "Thinking"
    static func workedFor(_ t: String) -> String { "Worked for \(t)" }
    static let worked = "What the agent did"
    static let toEnd = "To the newest"
    static let ownAnswer = "Type your own answer"
    /// Over what is written, when a question stands there that it doesn't answer; and when the one that it was to answer has gone
    static let asMessage = "This goes out as a message and doesn't answer the question."
    static let questionOver = "The question you were answering isn't open any more. This goes out as a message."
    static let submit = "Submit answer"
    static let answered = "Answered"
    static let emptyChat = "Send a message to start the conversation."
    static func waitsToSend(_ name: String) -> String { "Goes out when \(your(name)) is back" }
    static let sending = "Sending"
    static func notTaken(_ name: String) -> String { "\(name.isEmpty ? yourComputer : name) didn't take this" }
    static let rename = "Rename"
    static let pin = "Pin"
    static let unpin = "Unpin"
    static let archive = "Archive"
    static let pinned = "Pinned"
    static let projects = "Projects"
    static let searchChats = "Search chats"
    static let noChats = "No chats yet"
    static let nothingFound = "No chat with that name"
    static func chatsIn(_ k: Int) -> String { n(k, "chat") }
    static let workflows = "Workflows"
    static let workflowsHint = "Start with a workflow"
    static let allWorkflows = "All workflows" // the app's own
    // RC6: the Workflows and Projects pages, a new chat's agent
    static let noWorkflows = "No workflows yet"
    static let run = "Run"
    static let noProjects = "No projects yet"
    static let files = "Files"
    static let noFiles = "No files in this project yet."
    static let noChatToOpen = "Start a chat in this project to open its files."
    static let agent = "Agent"
    static let defaultAgent = "Default agent"
    static func stepsWithYou(_ k: Int, _ yours: Int) -> String { "\(n(k, "step")), \(yours) of them with you" }
    static let aboutWhat = "What should it be about?"
    static let project = "Project"
    static let alone = "On its own"
    static let start = "Start"

    // copies in the cloud, sealed (cloud-copies.md; the window's words are in crates/agg-view/src/strings.rs)
    static func onItsWay(_ computer: String, _ share: Int) -> String { "On its way from \(computer) · \(share) %" }
    static func partlyHere(_ computer: String, _ share: Int) -> String { "\(share) % is here. The rest comes when \(computer) is back." }
    static func onlyOn(_ computer: String, _ since: String?) -> String {
        "Only on \(computer), \(said(since).map { "offline since \($0)" } ?? "which can't be reached now"). It opens when \(computer) is back."
    }
    static func chatOnlyOn(_ computer: String, _ since: String?) -> String {
        "This chat is only on \(computer), \(said(since).map { "offline since \($0)" } ?? "which can't be reached now"). It opens when \(computer) is back."
    }
    static let copyDamaged = "This copy is damaged."
    static let chatStillComing = "Some of this chat hasn't arrived yet."
    static let pairAgain = "\(PRODUCT) has changed since this \(device) was connected, so it has to be connected once more."

    // the connection
    static let connect = "Connect this \(device)"
    static let connecting = "Connecting"
    static func connectingTo(_ name: String) -> String { "Connecting to \(name)" }
    // the number that a computer shows, typed here, and where it is found there
    static let numberTitle = "Type the number your computer shows"
    static let numberLead = "\(numberTitle)."
    static let numberField = "The number your computer shows"
    static let numberWhere = "Where to find it"
    static let howToNumber = ["Open \(PRODUCT) on your computer.", "Click the person beside the gear, then Add a device."]
    static let useCamera = "Use the camera" // the app's own
    static let atCode = "Point the camera at the code beside the number." // the app's own
    static func numberWrong(_ left: Int) -> String {
        left > 0 ? "That isn't the number. You can try \(left == 1 ? "once more" : "\(left) more times")." : "That was the third wrong try, so this number is used up. Get a new one on your computer."
    }
    static let numberGone = "No computer shows this number now. Check it, or get a new one on your computer: a number works once and for 5 minutes."
    static let numberNone = "That computer isn't connected to the service yet, so a phone can't reach it. Get the number on a computer that is."
    static let numberBusy = "Too many devices are trying this number right now. Wait a moment, then try again."
    static let numberNoAnswer = "Your computer doesn't answer. Check that it's on and that \(PRODUCT) is open there, then try again."
    static func codeTitle(_ name: String) -> String { "Connect this \(device) to \(name)?" }
    static func codeNow(_ name: String) -> String { "This \(device) is connected to \(name) now." }
    static let codeBody = "You'll see the chats and films on all your computers here, and you can write to the agents and approve their work."
    static let codeOwn = "Go on only if this code is on your own computer's screen right now. If it came in a link or a message, it could be someone else's computer."
    /// Where a phone gets connected: what becomes of the person's words, before the first of them (Apple's guideline 5.1.2)
    static let goesTo = "What you write or send here goes to your own computer, and from there to the company behind the agent you use, such as Anthropic for Claude or OpenAI for Codex." // the app's own
    // the app's own: before anything is connected, a computer that is made up (Core/Example.swift)
    static let lookAround = "Look around with an example"
    static let isExample = "This is an example"
    static let leaveExample = "Leave"
    static let exampleName = "Example computer"
    static let codeYes = "Connect"
    static func codeNo(_ name: String) -> String { "Stay with \(name)" }
    static let aText = "A text to read"
    static let somethingShown = "Something to look at"
    static func pageAtHome(_ name: String) -> String { "This page runs on \(your(name)). You can open it there." }
    static let noPicture = "Picture"
    static let linkTitle = "Open this link?"
    static let copyLink = "Copy link"
    static let refusedTitle = "Your computer didn't let this \(device) in"
    static let usedTitle = "This number has run out"
    static let usedBody = "A number and its code work once and for 5 minutes. Get a new one on your computer: click the person beside the gear, then Add a device."
    static let awayTitle = "Your computer doesn't answer"
    static let awayBody = "Wake it up and open \(PRODUCT) there, then try again."
    static let offBody = "Turn it on or wake it up. The app connects by itself." // the app's own
    static let offline = "This \(device) has no connection"
    static let off = "Your computer is off or asleep"
    static func offNamed(_ name: String) -> String { name.isEmpty ? off : "\(name) is off or asleep" } // the app's own
    static func seenAt(_ clock: String) -> String { "You see what was there at \(clock)." }
    // `names`: of the computers they wait for, when several are off
    static func kept(_ k: Int, _ names: [String] = []) -> String {
        "\(k == 1 ? "1 message goes" : "\(k) messages go") out when \(names.count > 1 ? "they're" : names.first.map { "\($0) is" } ?? "it's") back."
    }
    // where there are several computers, each by its name (crates/agg-view/src/strings.rs, `machine_offline` and those by it)
    static func onComputer(_ what: String, _ name: String) -> String { "\(what) on \(name)" }
    static let andOffline = ", offline"
    static func offlineSince(_ name: String, _ since: String?) -> String { said(since).map { "\(name) offline since \($0)" } ?? "\(name) is offline" }
    // beside its name
    static func offSince(_ since: String) -> String { "Offline since \(since)" }
    static let notReachable = "Not reachable now"
    static func cantReach(_ name: String) -> String { "\(name) can't be reached now" }
    static let offAll = "Your computers are off or asleep"
    static func offSome(_ k: Int) -> String { "\(k) computers are offline" }
    static func nameSince(_ name: String, _ since: String) -> String { "\(name) since \(since)" }
    static let yourComputers = "Your computers"
    static let oneOfYours = "one of your computers"
    static func notYours(_ name: String) -> String { "\(name) isn't one of your computers any more." }
    static let removedTitle = "This \(device) was removed"
    static let removedBody = "What your computers had shown here is deleted. To connect this \(device) again, get a new number on one of them."
    static let removedKept = "You had written this, and it wasn't sent:"
    static let copy = "Copy"
    static let copied = "Copied"
    static func newerTitle(_ name: String) -> String { "\(PRODUCT) on \(name) is newer" }
    static let newerBody = "Update \(PRODUCT) on this \(device) to get the version that fits." // the app's own
    static func olderTitle(_ name: String) -> String { "\(PRODUCT) on \(name) needs an update" }
    static let olderBody = "This app is newer than your computer's version. Update it there, then come back." // the app's own
    static let onlyLook = "This \(device) may look but not answer. You can change that on your computer: click the person beside the gear, then this \(device)."
    // a review an agent waits on (`ensemble review`), answered here as in the app's window
    static let review = "Review"
    static func reviewAsked(_ name: String) -> String { "The agent asks you to review \(name)" }
    static let reviewGone = "This review was answered somewhere else, or the agent stopped waiting."
    static func reviewKept(_ name: String) -> String { "Your answer is kept on this \(device). It goes out when \(your(name)) is back." }
    static func reviewNotShown(_ name: String) -> String { "The file isn't shown here. Open it on \(your(name)) to read it." }
    // adding a device from this phone, as in the account on the computer
    static let addDevice = "Add a device"
    static let addHow = "On a computer, open \(PRODUCT), click the person beside the gear, then Type a number, and type this one. On a phone, point the camera at the code."
    static let addCode = "The code for a phone's camera"
    static let addOnce = "It works once and for 5 minutes. After three wrong tries you need a new one."
    static let newNumber = "New number"
    static func addCame(_ name: String) -> String { "\(name) is connected" }
    static let addMay = "It may take part: read your chats, write in them and approve. You can change that on any of your computers: click the person beside the gear, then this device."
    static let addAnother = "Add another device"
    static let addNeeds = "A device can only be added while one of your computers is on."
    static let connected = "Connected"
    static let notNow = "Not now"
    static let notify = "Notify this \(device)"
    static let notifyAsk = "Shall this \(device) ring for you?" // the app's own
    static let notifyBody = "It rings when something waits for you, also while it's locked."
    static let notifyTest = "Send a test"
    static let notifySent = "Sent. It shows on this \(device) in a moment."
    static let sent = "Sent" // the app's own
    static let notifyNeeds = "This needs the connection. Try again when it's back."
    static let notifyRefused = "They are turned off for \(PRODUCT). Turn them on in this \(device)'s Settings, under Notifications, \(PRODUCT), then come back." // the app's own
    static let openSettings = "Open Settings" // the app's own
    static let notifyFailed = "This \(device) couldn't turn them on. Try again in a moment."
    static func unseen(_ name: String) -> String { "This isn't kept on this \(device). It shows as soon as \(your(name)) answers." }
    // answering in a notification: all of it the app's own
    static let dontAllow = "Don't allow"
    static let agentStopped = "The agent stopped"
    static let answerWaits = "Your answer hasn't gone out yet"
    /// `name`: of the computer that it waits for. None while the phone itself has no signal
    static func answerKept(_ words: String, _ name: String?) -> String { "“\(words)” is kept on this \(device). \(goesOut(name))" }
    static func approvalKept(_ name: String?) -> String { "Your approval is kept on this \(device). \(goesOut(name))" }
    static func noteKept(_ name: String?) -> String { "Your note is kept on this \(device). \(goesOut(name))" }
    private static func goesOut(_ name: String?) -> String { "It goes out when \(name.map { "\(your($0)) is back" } ?? "this \(device) has a connection")." }
    static func approvalStale(_ name: String) -> String { "A newer one has come in. Your approval was for the one before, so \(your(name)) didn't take it." }
    static let noteStale = "A newer one has come in. Your note was about the one before and wasn't sent."
    static let noticeOver = "This no longer waits for you, so nothing was sent."
    static let notAnswered = "Nothing was sent. Open \(PRODUCT) to answer."
    static let earlierDraft = "an earlier draft"
    static let commandLonger = "The command is longer than what fits here. Tap to read all of it."
    static let command = "Command"
    static let filmFirst = "Film, first picture"
    static func sendsThese(_ words: String) -> String { "\(send): \(words)" }
    // the lock screen, the Dynamic Island and the widget: all of it the app's own
    static let oneAtWork = "An agent is at work"
    static let openToSee = "Open \(PRODUCT) to see how it stands"
    static func asOf(_ clock: String) -> String { "As of \(clock)" }
    /// The person's turn, where there is room for three letters
    static let you = "You"
    static let openForWaits = "Open \(PRODUCT) to see what waits"
    static let widgetName = "What waits for you"
    static let widgetBody = "See how much waits for you, and the newest of it."
    static let exampleWaits = "A title for the ferry film"
    static let exampleAsks = "Which title should I put on the poster?"
    static let newChatHint = "Start a new chat"
    static let lockScreen = "Show agents on the lock screen"
    static let lockBody = "While an agent works, you see there what it does and how far it is, also when the \(device) is locked. Apple and our service learn how many agents you have at work, when and for how long, and when something about their work changes, it's your turn or an agent has stopped. They can't read what the agents work on."
    static let lockRefused = "Live Activities are turned off for \(PRODUCT). Turn them on in this \(device)'s Settings, then come back."
    static let lockAsk = "See this on the lock screen?"
    static let lockAskBody = "Then you don't have to open \(PRODUCT) to see how far it is. Apple and our service learn how many agents you have at work, when and for how long, and when something about their work changes, it's your turn or an agent has stopped. They can't read what the agents work on."
    static let showIt = "Show it"
    static let keepFor = "Keep chats and pictures"
    static func days(_ k: Int) -> String { n(k, "day") }
    static let keepBody = "That long you can read them without a connection. When you open the app, older ones are deleted from this \(device). They stay on your computer." // the app's own
    static let keepNone = "Keep nothing on this \(device)"
    static let keepsNone = "None" // the app's own
    static let keepNoneBody = "Chats and pictures then come from your computer each time, and you can't read them without it. What you write stays here until it's sent."
    static let badTitle = "This isn't a code for \(PRODUCT)" // the app's own
    static let offPair = "The connection broke off. Check this \(device)'s internet connection and try again."
    static let several = "You can choose more than one"
    static let secret = "This is sent once and not kept on this \(device)"
    static func permissionNeeds(_ name: String) -> String { "This needs the connection. Answer again when \(your(name)) is back." }
    static let goneChat = "This chat is no longer there"
    static let agents = "Agents"
    static let system = "System" // the app's own
    static let graphics = "Graphics" // the app's own
    static func details(_ shown: Bool) -> String { shown ? "Details are shown" : "Details are hidden" } // the app's own, for VoiceOver
    static let forgetGo = "Disconnect"
    static let yourComputer = "Your computer"
    static let thisPhone = "This \(device)"
    static let rights = ["look": "May look", "take_part": "May take part", "everything": "May do everything"]
    static let forget = "Disconnect this \(device)"
    static let forgetBody = "To connect again you need a new number from your computer."
    static let failed = "That didn't work"

    // photos and files that go along with a message (Send/): the app's own
    static let addFiles = "Add photos or files"
    static let takePhoto = "Take a photo"
    static let photos = "Photos"
    /// For VoiceOver: "Film, 38 seconds"
    static func filmOf(_ seconds: Double) -> String {
        "Film, \(Duration.seconds(seconds.rounded()).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(Locale(identifier: "en"))))"
    }
    static let ok = "OK"
    static let aFile = "File"
    static let makesReady = "Getting it ready"
    static func goesUp(_ share: Int) -> String { "\(share) % sent" }
    static let cantRead = "This can't be read."
    static let noSpace = "There isn't enough space left on this \(device) to send this."
    static let placeStays = "The file says where this was taken, and that couldn't be taken out. So it isn't sent."
    static func tooLarge(_ name: String, _ most: String) -> String { "“\(name)” is larger than \(most). That's the most one file can have." }
    static func tooMany(_ k: Int) -> String { "Up to \(k) files can go with one message." }
    static let cloudFull = "Too much is on its way already. Try again when some of it has arrived."
    static let usedUp = "Our service's free allowance for today is used up. This goes tomorrow, when you open \(PRODUCT)."
    static let nobodyIn = "Photos and files go through our service, and for that you have to be signed in. Sign in, then try again."
    static let emptyFile = "This file is empty."
    static let notUp = "This couldn't be sent."
    static func filesNeedUpdate(_ name: String) -> String { "\(PRODUCT) on \(your(name)) needs an update before it can take photos and files." }
    static let cameraOff = "\(PRODUCT) may not use the camera. You can change that in this \(device)'s Settings."
    // the sheet that other apps share with (Share/)
    static let shareWhat = "What is this for?"
    static let shareTo = "Where should it go?"
    static func newOn(_ name: String) -> String { "New chat on \(your(name))" }
    static func onItsWay(_ name: String) -> String { "On its way to \(your(name))" }
    static let notConnected = "This \(device) isn't connected yet"
    static let notConnectedBody = "Open \(PRODUCT) and connect it to your computer, then share this again."
    static let notSignedIn = "You aren't signed in"
    static let notSignedInBody = "Photos and files go through our service, and for that you have to be signed in. Open \(PRODUCT) and sign in, then share this again."

    private static func your(_ name: String) -> String { name.isEmpty ? "your computer" : name }
    private static func said(_ words: String?) -> String? { words?.isEmpty == false ? words : nil }
}

// Numbers, times and names in words
nonisolated extension W {
    static func n(_ count: Int, _ one: String) -> String { count == 1 ? "1 \(one)" : "\(count) \(one)s" }

    /// "Studio, Attic and MacBook"
    static func names(_ all: [String]) -> String {
        all.count < 2 ? all.first ?? "" : all.dropLast().joined(separator: ", ") + " and " + all.last!
    }

    /// 4829 1376
    static func spaced(_ number: String) -> String {
        number.count > 4 ? "\(number.prefix(4)) \(number.dropFirst(4))" : number
    }

    /// 0:06.6
    static func clock(_ seconds: Double?, tenths: Bool = true) -> String {
        let t = max(0, seconds ?? 0)
        let m = (t / 60).rounded(.down)
        let s = t - m * 60
        let k = Int((s * 10 + 1e-6).rounded(.down))
        let whole = tenths ? "\(k / 10).\(k % 10)" : "\(Int(s))"
        return "\(Int(m)):\(String(repeating: "0", count: max(0, (tenths ? 4 : 2) - whole.count)))\(whole)"
    }

    /// "7 min", "1 h 5 min"; nothing under a minute
    static func minutes(_ seconds: Double) -> String {
        let m = Int((seconds / 60).rounded(.down))
        if m < 1 { return "" }
        return m < 60 ? "\(m) min" : m % 60 > 0 ? "\(m / 60) h \(m % 60) min" : "\(m / 60) h"
    }

    /// What stands over a day in a list, and from when on it holds: "Today", "Yesterday", "Monday", and after a week the month, "November", with its year
    /// where that isn't this one. The app's own; in the calendar that the words are of, whichever the phone has
    static func dayOver(_ then: Date, now: Date = .now) -> (words: String, from: Date) {
        let c = Calendar(identifier: .gregorian), today = c.startOfDay(for: now), day = c.startOfDay(for: then)
        if day >= today { return ("Today", today) }
        let days = Int((today.timeIntervalSince(day) / 86400).rounded())
        if days == 1 { return ("Yesterday", day) }
        if days < 7 { return (["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][c.component(.weekday, from: then) - 1], day) }
        let its = c.dateComponents([.year, .month], from: then)
        let month = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][its.month! - 1]
        return (its.year == c.component(.year, from: now) ? month : "\(month) \(its.year!)", c.date(from: its)!)
    }

    /// "5 min ago", "just now": how long ago a time was (crates/agent-api/src/workflow/words.rs, `ago`)
    static func ago(_ at: String?, now: Date = .now) -> String {
        guard let then = date(at) else { return "just now" }
        let m = Int(max(0, now.timeIntervalSince(then)) / 60)
        if m < 1 { return "just now" }
        if m < 60 { return "\(m) min ago" }
        if m < 1440 { return "\(m / 60) h ago" }
        return m < 2880 ? "yesterday" : "\(m / 1440) days ago"
    }

    /// A time as the person's clock says it: "16:02"
    static func clockOf(_ at: String?) -> String { date(at).map(clockOf) ?? "" }

    static func clockOf(_ then: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: then)
        return "\(c.hour!):\(c.minute! < 10 ? "0" : "")\(c.minute!)"
    }

    /// "16:02", and on another day "16:02, Dec 12"
    static func hour(_ then: Date) -> String {
        Calendar.current.isDateInToday(then) ? clockOf(then) : "\(clockOf(then)), \(day(then))"
    }

    private static func day(_ then: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: then)
        return "\(["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][c.month! - 1]) \(c.day!)"
    }
}
