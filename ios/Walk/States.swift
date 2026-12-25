import UIKit
import XCTest

// What the pages look like in the states that one doesn't come upon every day, each in a picture. The names of the states are in ios/dev/ci/ways.mjs.
final class States: Walking {
    @MainActor func testBegins() {
        Walk(self).goes { w in
            try w.starts("bell", "Right after connecting: whether this phone may ring", state: "bell") { $0.lacks("Shall this phone ring for you?", "Not now") }
            try w.press("Not now", "The Inbox") { $0.lacks("wait") ?? $0.still("Shall this phone ring for you?") }
            w.cannot("camera", "A simulator has no camera, and the app offers it only where there is one.")
        }
    }

    @MainActor func testInbox() {
        Walk(self).goes { w in
            try w.starts("one", "One thing waits", state: "inbox-one") { $0.lacks("One thing waits for you", "Bee dance") }
            try w.starts("clear", "Nothing waits, and nobody is at work", state: "inbox-clear") { $0.lacks("Nothing waits for you", "When an agent needs you, you'll find it here.") }
            try w.starts("empty", "The same on a phone whose computer has no chats yet", state: "inbox-empty") { $0.lacks("Nothing waits for you") }
            try w.starts("off", "The computer is off: that it is, and a heron asleep", state: "inbox-asleep") { $0.lacks("Nothing waits for you", "Studio is off or asleep") }
            try w.starts("long", "A question of many words on the first card", state: "inbox-long") { s in s.lacks("The one from the museum's own archive") ?? w.crowds("The museum has sent two versions", under: "The film for the opening of the new harbor museum", s) }
            try w.starts("agents", "Nothing waits, and a heron flies for each of three agents", state: "inbox-flying") { $0.lacks("Nothing waits for you", "Three agents at work") }
            try w.press("Three agents at work", begins: true, "Who is at work, each with what it does", state: "at-work") { $0.lacks("At work", "Appify launch", "Night tram", "Drawings for the menu") }
        }
    }

    @MainActor func testChats() {
        Walk(self).goes { w in
            try w.starts("empty", at: "#/chats", "That there are none yet", state: "chats-empty") { $0.lacks("Chats", "No chats yet") }
            try w.starts("many", at: "#/chats", "More than sixty, the pinned one first, then by days", state: "chats-many") { $0.lacks("Pinned", "Sound of rain on a tent") }
            try w.step("Scroll down", "The bar has drawn back to the place that is open", state: "chats-scrolled") { w.app.swipeUp() } why: { s in s.button("Projects") ? "all three places still stand there" : s.button("Chats") ? nil : "the open place is gone too" }
            try w.starts("agents", at: "#/chats", "Five chats") { $0.lacks("Spring promo", "Appify launch") }
            try w.pushes("Spring promo", by: 130, "A button pins it", state: "chats-right") { s in s.button("Pin") ? nil : "there is no “Pin”" }
            try w.press("Pin", "It stands on top, and the computer has it") { s in w.asked("chat.pin", ["chat": "spring"]) ?? s.lacks("Pinned") }
            try w.pushes("Checkout on small screens", by: -130, "A button puts it into the archive", state: "chats-left") { s in s.button("Archive") ? nil : "there is no “Archive”" }
            try w.press("Archive", "It is gone from the list, and the computer has it") { s in w.asked("chat.archive", ["chat": "shop1"]) ?? s.still("Checkout on small screens") }
            try w.press("Drawings for the menu", begins: true, for: 1.2, "All that can be done with it", state: "chats-hold") { $0.lacks("Rename", "Pin", "Archive") }
            try w.press("Rename", "The name in a field") { $0.lacks("Save", "Drawings for the menu") ?? $0.overlaps("Rename", under: "Sheet Grabber") }
            try w.starts("many", at: "#/projects", "Twelve projects", state: "projects-many") { $0.lacks("Acme", "shop", "Harbor") }
            try w.starts("", at: "#/project/" + String(repeating: "5a", count: 16) + "%2Facme", "A project with two chats, its files and a new chat", state: "project-chats") { $0.lacks("Acme", "Summer promo", "Spring promo", "Files", "New chat") }
        }
    }

    @MainActor func testChat() {
        Walk(self).goes { w in
            try w.starts("agents", at: Walk.chat("appify"), "An agent at work") { $0.lacks("Clip 10 is in work.") }
            try w.press("Clips", begins: true, "Every step, from the one in work on", state: "chat-steps") { $0.lacks("Recordings", "Rough cut", "9 of 14") }
            try w.starts("films", at: Walk.chat("bee"), "A long chat, at its newest") { $0.lacks("Draft 3 is ready.") ?? $0.still("To the newest") }
            try w.tapsClock("Its beginning, where it stays, and a button that leads to the newest") { $0.lacks("Make a short film about", "To the newest") }
            try w.press("To the newest", "The newest again") { $0.lacks("Draft 3 is ready.") ?? $0.still("To the newest") }
            try w.starts("films", at: Walk.chat("spring"), "A chat in which nothing goes on") { $0.lacks("Ideas for the spring promo?") }
            try w.step("Press the box", "The keyboard, and the words over it", state: "chat-keyboard") { try w.field("Message").tap() } why: { s in w.app.keyboards.firstMatch.exists ? s.lacks("Three directions") : "there is no keyboard" }
            try w.starts("", at: Walk.chat("index", on: "7c"), "A chat on the computer that is off, which it says", state: "chat-off") { $0.lacks("Make the index.", "MacBook offline since") }
            try w.starts("", at: Walk.chat("printer"), "A field for a password, and what becomes of it", state: "chat-secret") { $0.lacks("What is the password of your printer's account?", "This is sent once and not kept on this phone") }
            try w.starts("", at: Walk.chat("poster"), "Two questions together, in the first of which one can choose several") { $0.lacks("Which sizes do you need?", "You can choose more than one") }
            try w.press("A2", "It is marked") { $0.lacks("A2") }
            try w.press("Square for posts", "This one too, and nothing can be sent before the second question has its answer", state: "chat-several") { $0.still("Submit answer") }
            try w.press("The shop around the corner", below: true, "Now all of it can be sent, by a button that stands over the box") { _ in w.hides("Submit answer") }
            try w.press("Submit answer", "The computer has all that was marked, and the agent goes on with it", within: 12) { s in
                w.asked("chat.answer", ["chat": "poster", "request": "q3"]) ?? s.still("Submit answer") ?? s.lacks("Good: A2, Square for posts; The shop around the corner.")
            }
            try w.starts("", at: Walk.chat("spring"), "A chat in a project") { $0.lacks("Spring promo") }
            try w.press("More", "Whose it is, on which computer, and what can be done with it", state: "chat-menu") { $0.lacks("Rename", "Pin", "Archive", "Acme") }
        }
    }

    @MainActor func testStep() {
        Walk(self).goes { w in
            try w.starts("", at: Walk.draft("bee-de", "storyboard"), "Six pictures", state: "step-pictures") { $0.lacks("Do the six pictures tell it without the words?", "Approve") }
            try w.starts("cover", at: Walk.draft("cover", "covers"), "One of three pictures is to be chosen") { $0.lacks("Which cover should it get?", "This one") }
            try w.step("Push the picture to the left", "The next one", state: "step-choose") {
                let from = w.app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.24))
                from.press(forDuration: 0.05, thenDragTo: w.app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.24)))
            } why: { $0.lacks("2 of 3", "This one") }
            try w.press("This one", "The computer has which one", within: 10) { _ in w.asked("step.send", ["chat": "cover", "step": "covers", "version": "covers/@1"]) }
            try w.starts("films", at: Walk.draft("harbor", "script"), "A text, with what is asked over it", state: "step-text") { $0.lacks("Is the ending too quiet?", "Approve") }
            try w.starts("films", at: Walk.draft("bee", "film"), "A film") { $0.lacks("Draft 3") }
            try w.press("Full screen", "The film alone, with the way back and through it", state: "step-full") { s in s.button("Close") ? s.still("Approve") : "there is no “Close”" }
            try w.press("Close", "The draft again") { $0.lacks("Approve") }
            try w.step("Turn the phone on its side", "The film beside its words, and both answers", state: "step-side") { XCUIDevice.shared.orientation = .landscapeLeft; w.rest(1) } why: { $0.lacks("Draft 3", "Write a note", "Approve") }
        }
    }

    @MainActor func testPerson() {
        Walk(self).goes { w in
            try w.starts("films everything", "The Inbox") { $0.lacks("Three things wait for you") }
            try w.press("Your computer", "The person's page") { $0.lacks("Your computers", "Studio", "MacBook") }
            try w.press("Studio", begins: true, "What this computer is", state: "computer-details") { $0.lacks("System", "RTX 4090") }
            try w.press("Keep chats and pictures", begins: true, below: true, "How long, and nothing at all as one of the choices", state: "keep") { $0.lacks("30 days", "Keep nothing on this phone") }
            try w.press("30 days", "It says so on the page") { $0.lacks("30 days") ?? $0.still("Keep nothing on this phone") }
            try w.press("Disconnect this phone", begins: true, below: true, "It asks once more") { $0.lacks("To connect again you need a new number from your computer.", "Cancel") }
            try w.press("Cancel", "It is still connected") { $0.lacks("Disconnect this phone") ?? $0.still("To connect again") }
            try w.press("Add a device", below: true, "A number for the new device, and the code for a phone's camera", state: "device-number") { $0.lacks("Add a device", "4 2 8 1 5 7", "The code for a phone's camera") }
            w.rest(4)
            try w.looks("The number is there still", within: 0) { $0.lacks("4 2 8 1 5 7") }
        }
    }

    @MainActor func testComputers() {
        Walk(self).goes { w in
            try w.starts("single", "One computer alone, whose name nothing has to say", state: "single") { $0.lacks("Bee dance") ?? $0.still("Studio") }
            try w.starts("films look", at: Walk.draft("bee", "film"), "A draft on a phone that may only look", state: "look") { $0.lacks("This phone may look but not answer.") ?? $0.still("Approve") }
            try w.starts("films refuses", at: Walk.chat("spring"), "A chat") { $0.lacks("Spring promo") }
            try w.type("Take the second one", in: "Message", "It stands in the box") { $0.lacks("Take the second one") }
            try w.press("Send", "That the computer didn't take it, and why", state: "refused") { $0.lacks("Take the second one", "The agent isn't signed in on Studio any more.") }
            try w.starts("older", "The computer's Ensemble needs an update", state: "older") { $0.lacks("Ensemble on Studio needs an update") }
            try w.starts("newer", "This phone's needs one", state: "newer") { $0.lacks("Ensemble on Studio is newer") }
            w.cannot("logos", "The code that is compiled here has only the logos that may be given away. The others stand in the app that is built elsewhere.")
        }
    }

    /// The order in which the main pages are read out, as iOS hands it on. VoiceOver itself isn't in a simulator
    @MainActor func testOrder() {
        Walk(self).goes { w in
            for (page, at, says) in [("Inbox", "#/", "Three things wait for you"), ("Chats", "#/chats", "Search chats"), ("Projects", "#/projects", "Acme"), ("Chat", Walk.chat("bee"), "Draft 3 is ready."),
                                     ("A film's draft", Walk.draft("bee", "film"), "Approve"), ("New chat", "#/new", "Ask anything"), ("The person's page", "#/computer", "Your computers")] {
                try w.starts("films", at: at, page) { $0.lacks(says) }
                try w.reads(page)
            }
        }
    }

    @MainActor func testMotion() {
        Walk(self).goes { w in
            for (on, sees, state) in [("off", "The clouds go up, and the sky is clear", "motion"), ("on", "With Reduce Motion they only fade", "motion-reduced")] {
                try w.step("Reduce Motion \(on)", "The phone has it so", on: w.phone, within: 1) {
                    try w.mac("motion \(on)")
                    w.rest(1)
                } why: { _ in UIAccessibility.isReduceMotionEnabled == (on == "on") ? nil : "the phone hasn't heard of it" }
                try w.starts("permission", "One thing waits") { $0.lacks("One thing waits for you", "Allow") }
                try w.moves("Allow", sees, state: state)
                try w.looks("Nothing waits any more") { $0.lacks("Nothing waits for you") }
            }
            try w.mac("motion off")
        }
    }
}

/// The smallest iPhone that has iOS 26, 375 x 667 points: what the main pages have to say and to press has room there
final class Small: Walking {
    @MainActor func testSmall() {
        Walk(self).goes { w in
            try w.starts("films", "The Inbox, with the places under it", state: "small") { _ in w.hides("Your computer", "Inbox", "Chats", "Projects", "New chat") }
            try w.press("Bee dance", begins: true, "The film, what is asked, and both answers", state: "small") { s in s.lacks("Draft 3", "Does she stay in the middle this time?") ?? w.hides("Close", "Full screen", "Write a note", "Approve") }
            try w.press("Write a note", "The film is still seen over the keyboard", state: "small") { s in s.lacks("What should change here?") ?? w.hides("Play", "Cancel") }
            try w.starts("films", at: Walk.chat("bee"), "A chat with its pill and its box", state: "small") { s in s.lacks("Message") ?? w.hides("Look", "More") }
            try w.step("Press the box", "The keyboard, and what was said over it", state: "small") { try w.field("Message").tap() } why: { s in w.app.keyboards.firstMatch.exists ? s.lacks("Bee dance") : "there is no keyboard" }
            try w.starts("", at: Walk.chat("harbor-title"), "A question with three choices", state: "small") { _ in w.hides("Low Water", "The Last Ferry") }
            // With rows that high SwiftUI has to guess the most about those it hasn't measured
            try w.starts("films", at: Walk.chat("bee"), letters: "AccessibilityM", "A long chat with larger letters, at its newest") { $0.lacks("The sound is the same as in Draft 1.") ?? $0.still("To the newest") }
            try w.tapsClock("Its beginning, where it stays") { $0.lacks("Make a short film about", "To the newest") }
            try w.starts("films", at: "#/new", "A new chat, with the keyboard and all that is chosen over it", state: "small") { _ in w.hides("Your computer", "Agent", "Project", "Add photos or files") }
            try w.starts("films", at: "#/computer", "The person's page", state: "small") { $0.lacks("Your computers", "Notify this phone") }
            try w.starts("start", "The first page, with every way to begin", state: "small") { _ in w.hides("Continue with Apple", "Continue with Google", "Continue with GitHub", "Connect without an account", "Look around with an example") }
            try w.press("Connect without an account", "The number, and where to find it", state: "small") { _ in w.hides("Where to find it") }
        }
    }

    /// Both rise in the tray, where one takes the place of the other. By the address, as the pictures are made: a link and a notification go the same way from there
    @MainActor func testOtherInTray() {
        Walk(self).goes { w in
            let flow = "#/run/" + String(repeating: "5a", count: 16) + "%2Fbuilt-in%3Ahyperframes"
            try w.starts("films", at: flow, "The page that runs the workflow") { $0.lacks("HyperFrames film", "What should it be about?") }
            for n in 1...20 {
                try w.step("Open New chat, time \(n)", "After two seconds it is there, and nothing of the workflow's page", within: 0) { try w.tell("#/new"); w.rest(2) } why: { $0.lacks("New chat", "Ask anything") ?? $0.still("What should it be about?") }
                try w.step("Open the workflow's page again", "And the other way round", within: 0) { try w.tell(flow); w.rest(2) } why: { $0.lacks("HyperFrames film", "What should it be about?") ?? $0.still("Ask anything") }
            }
        }
    }
}
