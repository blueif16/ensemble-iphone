import XCTest

// The ways through the app. Each begins with what the sample's computers have (SCENE, Core/Sample.swift), and after each press it looks whether what a person
// expects is there. What the computers were asked counts as much as what the screen shows.

final class Ways: Walking {
    // ---------- one is open, and another one is opened from elsewhere ----------

    private static let bee = "Does she stay in the middle this time?", tram = "Is the rain quiet enough now?"

    @MainActor func testOtherDraftByLink() {
        Walk(self).goes { w in
            try w.starts("films", "Three things wait, the bee's film first") { $0.lacks("Three things wait for you", "Bee dance", Self.bee) }
            try Self.opensBee(w)
            try w.link(Walk.draft("tram", "film"), "Now it is the draft of “Night tram”, with its question") { Self.isTram($0) }
            try Self.approvesTram(w)
        }
    }
    @MainActor func testOtherDraftByNotice() {
        Walk(self).goes { w in
            try w.starts("films", "Three things wait") { $0.lacks("Three things wait for you") }
            try w.turnsNoticesOn()
            try Self.opensBee(w)
            try Self.tapsNotice(w, "Now it is the draft of “Night tram”, with its question") { Self.isTram($0) }
            try Self.approvesTram(w)
        }
    }
    @MainActor func testOtherDraftByPill() {
        Walk(self).goes { w in
            try w.starts("comes", "One film waits, and the pill says that an agent is at work on the other") { $0.lacks("One thing waits for you", Self.bee, "Night tram", "Rendering the film") }
            try Self.opensBee(w)
            try w.press("Close", "The Inbox is back") { $0.lacks("One thing waits for you") ?? $0.still("Approve") }
            try w.press("Night tram", begins: true, "The chat of “Night tram”, where the agent is still at work") { $0.lacks("The rain is too loud.", "Rendering the film") }
            try w.step("Its film gets ready", "The pill has the new draft, with a button that opens it", within: 12) { try w.tell("!film") } why: { s in s.button("Look") ? nil : "there is no button “Look”" }
            try w.press("Look", "It is the draft of “Night tram”, with its question") { Self.isTram($0) }
            try Self.approvesTram(w)
        }
    }

    /// The other places stay as they were left, but what lay over them doesn't lie over the new page
    @MainActor func testOtherOverSheet() {
        Walk(self).goes { w in
            try w.starts("films", "Three things wait") { $0.lacks("Three things wait for you") }
            try w.turnsNoticesOn()
            try w.press("Chats", "All chats") { $0.lacks("Search chats", "Spring promo") }
            try Self.renamesSpring(w)
            try Self.tapsNotice(w, "Now it is the draft of “Night tram”, and no sheet lies over it") { $0.still("Sheet Grabber") ?? Self.isTram($0) ?? w.hides("Approve") }
            try w.starts("films", at: "#/projects", "The projects") { $0.lacks("Acme", "shop") }
            try w.press("shop", begins: true, "The project, with its files") { $0.lacks("Files", "README.md") }
            try w.press("README.md", begins: true, "The file in a sheet") { $0.lacks("README.md", "Sheet Grabber") }
            try w.link(Walk.draft("tram", "film"), "Now it is the draft of “Night tram”, and no sheet lies over it") { $0.still("Sheet Grabber") ?? Self.isTram($0) ?? w.hides("Approve") }
            try Self.approvesTram(w)
            try w.starts("films", at: "#/chats", "All chats") { $0.lacks("Search chats", "Spring promo") }
            try Self.renamesSpring(w)
            try w.link("#/new", "A new chat, and no other sheet") { $0.still("Sheet Grabber") ?? $0.lacks("Ask anything") ?? w.hides("Add photos or files") }
            try w.starts("films", at: "#/chats", "All chats") { $0.lacks("Search chats", "Bee dance") }
            try w.press("Bee dance", begins: true, "Its chat, with the button that opens the draft") { $0.lacks("Draft 3 is ready.", "Look") }
            try w.press("Look", "The draft") { $0.lacks("Draft 3", "Approve") }
            try w.press("Full screen", "The film alone") { s in s.button("Close") ? s.still("Approve") : "there is no “Close”" }
            try w.link(Walk.draft("tram", "film"), "Now it is the draft of “Night tram”, and the film no longer lies over it") { Self.isTram($0) ?? w.hides("Approve") }
        }
    }
    @MainActor private static func renamesSpring(_ w: Walk) throws {
        try w.press("Spring promo", begins: true, for: 1.2, "All that can be done with it") { $0.lacks("Rename") }
        try w.press("Rename", "Its name in a field, in a sheet") { $0.lacks("Save", "Sheet Grabber") }
    }

    /// While one is elsewhere, a notification comes about “Night tram”, and one presses it
    @MainActor private static func tapsNotice(_ w: Walk, _ sees: String, why: (Seen) -> String?) throws {
        var notice: XCUIElement?
        try w.step("Leave the app, and a notification comes about “Night tram”", "It is there", on: w.phone, within: 20) {
            try w.tell("!ring second 4")
            XCUIDevice.shared.press(.home)
            notice = w.banner("Night tram")
        } why: { _ in notice == nil ? "no notification came" : nil }
        try w.step("Press the notification", sees, within: 15, { notice?.tap() }, why: why)
    }

    @MainActor private static func opensBee(_ w: Walk) throws {
        try w.press("Bee dance", begins: true, "The draft of “Bee dance”, with its question and its film") { s in
            s.lacks("Bee dance", "Draft 3", bee, "Approve") ?? (w.everAsked("file.open", "film-v003.mp4") ? nil : "its film was never asked for")
        }
    }
    @MainActor private static func isTram(_ s: Seen) -> String? { s.still(bee, "Draft 3") ?? s.lacks("Night tram", "Draft 2", tram, "Approve") }
    @MainActor private static func approvesTram(_ w: Walk) throws {
        try w.looks("The film on the page is the one of “Night tram”") { _ in w.everAsked("file.open", "tram-v002.mp4") ? nil : "its film was never asked for" }
        try w.press("Approve", "The approval is for the second draft of “Night tram” and for nothing else") { _ in w.asked("step.approve", ["chat": "tram", "step": "film", "version": "tram-v002.mp4@2"]) }
    }

    @MainActor func testOtherChatByLink() {
        Walk(self).goes { w in
            let own = "Make it warmer than last year", other = "Test it on the smallest phone"
            try w.starts("films", at: Walk.chat("spring"), "The chat “Spring promo”") { $0.lacks("Spring promo", "Ideas for the spring promo?") }
            try w.type(own, in: "Message", "It stands in the box") { $0.lacks(own) }
            try w.link(Walk.chat("shop1"), "The chat “Checkout on small screens”, and nothing is written in its box") { $0.lacks("Checkout on small screens", "The pay button is under the keyboard on small phones.") ?? $0.still(own) }
            try w.type(other, in: "Message", "Only this stands in the box") { $0.lacks(other) ?? $0.still(own) }
            try w.press("Send", "It goes to this chat, without the words of the other one") { s in w.asked("chat.send", ["chat": "shop1", "words": other]) ?? s.lacks(other) ?? s.still(own) }
            try w.link(Walk.chat("spring"), "The first chat has its words still, and not the others") { $0.lacks("Spring promo", own) ?? $0.still(other) }
        }
    }

    // ---------- answering ----------

    @MainActor func testFilm() {
        Walk(self).goes { w in
            try w.starts("films", "The Inbox has three things, on the first card the film with its picture", state: "card-picture") { $0.lacks("Three things wait for you", "Bee dance", "Does she stay in the middle this time?", "Night tram", "Harbor film") }
            try w.press("Bee dance", begins: true, "The draft, with what is asked and both answers") { $0.lacks("Bee dance", "Draft 3", "Does she stay in the middle this time?", "Write a note", "Approve") }
            let from = w.clock
            try w.press("Play", "The film goes on: the button says Pause, and its second is another one", within: 15) { s in s.button("Pause") ? w.clock == from ? "it stands at \(from ?? "no second")" : nil : "there is no “Pause”" }
            try w.press("Pause", "It stands still") { s in s.button("Play") ? nil : "there is no “Play”" }
            try w.press("Write a note", "The field for it, and the keyboard", state: "step-note") { $0.lacks("What should change here?", "Cancel") }
            try w.type("The sun comes in too late here", in: "What should change here?", "It stands in the field") { $0.lacks("The sun comes in too late here") }
            try w.press("Add note", "The note stands under the draft, and the button sends it", state: "step-send") { s in s.lacks("The sun comes in too late here", "Send 1 note") ?? s.still("Approve") }
            try w.press("Send 1 note", "The computer has the note, about this draft, and the Inbox is back") { s in
                w.asked("step.send", ["chat": "bee", "step": "film", "version": "film-v003.mp4@3"]) ?? (w.everAsked("step.send", "The sun comes in too late here") ? nil : "its words weren't sent") ?? s.lacks("things wait for you")
            }
            try w.looks("The next draft comes by itself", within: 15) { $0.lacks("Is it what you meant?") }
            try w.press("Bee dance", begins: true, "The new draft, and what was said the time before") { $0.lacks("Draft 4", "Is it what you meant?", "Your 1 note on Draft 3", "The sun comes in too late here") }
            try w.press("Approve", "The computer has the approval, and one thing less waits", within: 12) { s in w.asked("step.approve", ["chat": "bee", "step": "film", "version": "film-v004.mp4@4"]) ?? s.lacks("Two things wait for you") }
        }
    }

    @MainActor func testChoice() {
        Walk(self).goes { w in
            try w.starts("", at: Walk.chat("harbor-title"), "The question with its three choices") { $0.lacks("Which title should I set on the poster?", "Low Water", "The Last Ferry", "Slack Tide") }
            try w.press("Slack Tide", begins: true, "It is marked, and now there is a button that sends it", state: "chat-picked") { $0.lacks("Submit answer") }
            try w.press("Submit answer", "The computer has the choice, and the chat says what was answered", within: 10) { s in w.asked("chat.answer", ["chat": "harbor-title", "request": "q1", "choice": "c"]) ?? s.still("Submit answer") }
            try w.looks("The agent goes on with it", within: 12) { $0.lacks("Good: Slack Tide.") }
        }
    }
    @MainActor func testOwnWords() {
        Walk(self).goes { w in
            try w.starts("", at: Walk.chat("harbor-title"), "The question, and the box is there for an answer of one's own") { $0.lacks("Which title should I set on the poster?", "Type your own answer") }
            try w.type("Night boats", in: "Type your own answer", "It stands in the box") { $0.lacks("Night boats") }
            try w.press("Send", "The computer has it as the answer and not as a message", within: 10) { s in w.asked("chat.answer", ["chat": "harbor-title", "request": "q1", "words": "Night boats"]) ?? s.lacks("Night boats") }
            try w.looks("The agent goes on with it", within: 12) { $0.lacks("Good: Night boats.") }
        }
    }
    @MainActor func testPermission() {
        Walk(self).goes { w in
            try w.starts("permission", "The card says what the agent wants to do, with the command and three answers", state: "inbox-permission") { $0.lacks("One thing waits for you", "I'd like to install FFmpeg to join the clips.", "winget install ffmpeg", "Allow", "Don't allow") }
            try w.press("Allow", "The computer has it, and nothing waits any more", within: 12) { s in w.asked("chat.answer", ["chat": "summer", "request": "p1", "choice": "accept"]) ?? s.lacks("Nothing waits for you") }
            try w.starts("permission", at: Walk.chat("summer"), "The same in its chat") { $0.lacks("winget install ffmpeg", "Don't allow") }
            try w.press("Don't allow", "The computer has the refusal, and the question is gone", within: 12) { s in w.asked("chat.answer", ["chat": "summer", "request": "p1", "choice": "decline"]) ?? s.still("Allow for this chat") }
        }
    }

    // ---------- beginning, finding, stopping ----------

    @MainActor func testNewChat() {
        Walk(self).goes { w in
            let words = "Draw a map of the harbor"
            try w.starts("films both", "The Inbox") { $0.lacks("Three things wait for you") }
            try w.press("New chat", "A page to write on, with the keyboard, and under it where it goes") { $0.lacks("Ask anything", "Studio", "Default agent") }
            try w.type(words, in: "Ask anything", "It stands there") { $0.lacks(words) }
            try w.press("Your computer", "Both computers, to choose from") { $0.lacks("Studio", "MacBook") }
            try w.press("MacBook", "It goes to the MacBook now") { s in s.value(of: "Your computer") == "MacBook" ? nil : "it says “\(s.value(of: "Your computer") ?? "nothing")”" }
            try w.press("Add photos or files", "Where from") { $0.lacks("Photos", "File") }
            try w.press("Photos", "iOS's own page with the photos", within: 20) { s in s.picture("Photo") ? nil : "there are no photos" }
            try w.step("Take the first photo, and add it", "It stands with the message", within: 25) {
                try w.touches(.image, "Photo")
                try w.touches(.button, "Done", within: 5)
            } why: { $0.lacks(words, "Picture") }
            try w.press("Start", "The MacBook has the words with the photo, and the new chat is open", within: 20) { s in
                w.asked("chat.new", ["words": words], of: "MacBook") ?? (w.everAsked("chat.new", "sent") ? nil : "the photo didn't go along") ?? s.lacks(words) ?? s.still("Ask anything")
            }
            try w.looks("The agent has begun", within: 12) { $0.lacks("I've begun.") }
        }
    }
    @MainActor func testWorkflow() {
        Walk(self).goes { w in
            try w.starts("comes", "The Inbox") { $0.lacks("One thing waits for you") }
            try w.press("New chat", "Under the field, the workflows one can start with") { $0.lacks("Start with a workflow", "HyperFrames film") }
            try w.press("HyperFrames film", begins: true, "What it is for, and its steps") { $0.lacks("HyperFrames film", "Storyboard", "Run") }
            try w.press("Run", "What it should be about") { $0.lacks("What should it be about?") }
            try w.type("How a lighthouse works", in: "What should it be about?", "It stands there") { $0.lacks("How a lighthouse works") }
            try w.press("Run", "The computer runs this workflow with these words, and its chat is open", within: 12) { s in
                w.asked("workflow.run", ["workflow": "built-in:hyperframes", "words": "How a lighthouse works"]) ?? s.lacks("How a lighthouse works") ?? s.still("What should it be about?")
            }
        }
    }
    @MainActor func testSearchAndStop() {
        Walk(self).goes { w in
            try w.starts("agents", "Nothing waits, three agents are at work") { $0.lacks("Nothing waits for you", "Three agents at work") }
            try w.press("Chats", "All chats") { $0.lacks("Search chats", "Appify launch", "Spring promo") }
            try w.type("appi", in: "Search chats", "Only the one that is called so") { $0.lacks("Appify launch") ?? $0.still("Spring promo", "Night tram") }
            try w.press("Appify launch", begins: true, "Its chat, where the agent is at work, with a button that stops it", state: "chat-works") { s in s.lacks("Clip 10 is in work.", "Rendering clip 10") ?? (s.button("Stop") ? nil : "there is no “Stop”") }
            try w.press("Stop", "The computer has it, and the agent is no longer at work", state: "chat-stopped") { s in w.asked("chat.stop", ["chat": "appify"]) ?? (s.button("Stop") ? "“Stop” is still there" : nil) ?? s.still("Rendering clip 10") }
            try w.starts("agents", at: "#/chats", "All chats once more") { $0.lacks("Search chats") }
            try w.type("zebra", in: "Search chats", "That there is none") { $0.lacks("No chat with that name") }
        }
    }

    // ---------- who they are ----------

    @MainActor func testLookAround() {
        Walk(self).goes { w in
            try w.starts("start", "The first page: what the app is for, and how to begin", state: "start") { $0.lacks("Meet Ensemble", "Continue with Apple", "Connect without an account", "Look around with an example") }
            try w.press("Look around with an example", "The app with an example, which it says, and a way out", within: 12) { $0.lacks("This is an example", "Leave", "wait") }
            try w.press("Chats", "The example's chats") { $0.lacks("This is an example", "Search chats") }
            try w.press("Inbox", begins: true, "What waits in the example") { $0.lacks("This is an example", "wait") }
            try w.press("Leave", "The first page is back, and nothing of the example") { $0.lacks("Meet Ensemble", "Look around with an example") ?? $0.still("This is an example") }
        }
    }
    @MainActor func testSignIn() {
        Walk(self).goes { w in
            try w.starts("start", "The first page with the logins") { $0.lacks("Continue with Apple", "Continue with Google", "Continue with GitHub") }
            try w.press("Continue with Apple", "Apple's own sheet, or its question for an Apple Account, which a simulator hasn't", on: w.phone, within: 20, state: "apple") { s in
                ["Apple Account", "Apple ID", "Sign in with Apple", "Sign in to"].contains(where: s.has) ? nil : s.lacks("Apple Account")
            }
            try w.step("Close it", "The first page is as it was, or says why nobody was signed in", within: 15) {
                if !w.answers("Close", within: 2), !w.answers("Cancel", within: 2) { try w.find("Close", within: 4).tap() }
            } why: { $0.lacks("Continue with Google") }
            try w.press("Connect without an account", "The page for the number that a computer shows", state: "number") { s in
                s.lacks("Type the number your computer shows", "Where to find it") ?? ((w.app.textFields.firstMatch.placeholderValue ?? "").isEmpty ? nil : "over the boxes stands what the field is called")
            }
            try w.press("Where to find it", "How one gets the number") { $0.lacks("Add a device") }
        }
    }
    @MainActor func testAccount() {
        Walk(self).goes { w in
            try w.starts("films signed login", "The Inbox") { $0.lacks("Three things wait for you") }
            try w.press("Robin, Your computer", "Their page, with who they are on top") { $0.lacks("Robin", "robin@example.com", "Your computers", "Notify this phone") }
            try w.press("Robin", begins: true, "Their account: what the cloud has, and the devices", state: "account") { $0.lacks("In our cloud", "robin@example.com") }
            try w.press("MacBook", begins: true, below: true, "What there is of this device", state: "account-device") { $0.lacks("MacBook", "What your other devices can open") }
            try w.step("Draw the sheet down", "The account is back") { w.app.swipeDown(velocity: .fast) } why: { $0.lacks("Studio") ?? $0.still("What your other devices can open") }
            try w.press("Delete account", below: true, "What goes and what stays, before anything is deleted", state: "account-delete") { $0.lacks("Delete your account?", "What goes") }
            try w.press("Delete account", "It asks for a login first and has deleted nothing", state: "account-login") { $0.lacks("Nothing was deleted.", "Continue with Google") }
        }
    }
}

extension Walk {
    /// Where the open film stands, as it is read out
    var clock: String? { (try? Seen(app))?.value(of: "Place in the film") }

    /// By the switch on the person's page, and back to where they were
    func turnsNoticesOn() throws {
        try press("Your computer", "The person's page") { $0.lacks("Notify this phone") }
        try press("Notify this phone", begins: true, is: .switch, "It is on, and one can send a test", within: 20) { s in
            answers("Allow", within: 1)
            return s.lacks("Send a test")
        }
        try press("Close", "The Inbox is back") { $0.lacks("wait for you") ?? $0.still("Notify this phone") }
    }
}
