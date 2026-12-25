import XCTest

// Where the app shows itself outside of the app: the lock screen, the Dynamic Island, notifications, the share sheet, widgets, Control Center, and the
// microphone. Whatever is iOS's own there may look different with its next version, so what fails on the way to it isn't counted as the app's fault (`tries`).
final class Outside: Walking {
    @MainActor func testLockScreen() {
        Walk(self).goes { w in
            try w.starts("agents", "Three agents are at work") { $0.lacks("Three agents at work") }
            try w.press("Your computer", "The person's page") { $0.lacks("Your computers") }
            try w.press("Show agents on the lock screen", begins: true, is: .switch, below: true, "It is on, and the computer has been told", within: 15) { s in
                w.asked("live.on") ?? (s.value(of: s.whole("Show agents on the lock screen") ?? "") == "1" ? nil : "the switch isn't on")
            }
            try w.step("Go to the home screen", "The Dynamic Island has the agent and how far it is", on: w.phone, state: "island") { XCUIDevice.shared.press(.home); w.rest(2) } why: { $0.lacks("Appify launch") }
            w.tries("island-open") {
                try w.step("Hold the Dynamic Island", "It opens", on: w.phone, state: "island-open") {
                    w.phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 34)).press(forDuration: 1.5)
                } why: { $0.lacks("Appify launch") }
            }
            try w.step("Lock the phone, and wake it", "The agent stands on the lock screen, with what it does", on: w.phone, within: 12, state: "lock-works") { XCUIDevice.shared.press(.home); try w.locks() } why: { $0.lacks("Appify launch", "Clips") }
            try w.step("Back in the app, the agent has its film ready; lock the phone again", "That it is the person's turn", on: w.phone, within: 12, state: "lock-yours") {
                XCUIDevice.shared.press(.home)
                w.app.activate()
                try w.tell("!run yours")
                w.rest(1)
                try w.locks()
            } why: { $0.lacks("Bee dance", "Does she stay in the middle this time?") }
            XCUIDevice.shared.press(.home)
        }
    }

    @MainActor func testNotices() {
        Walk(self).goes { w in
            try w.starts("films", "The Inbox") { $0.lacks("Three things wait for you") }
            try w.turnsNoticesOn()
            try w.step("A notification comes about a film", "What is asked, under the name of its chat", on: w.phone, within: 15, state: "notice") { try w.tell("!ring film 1") } why: { $0.lacks("Bee dance", "Does she stay in the middle this time?") }
            // The page of the opened one and its buttons are the app's own (NoticeAnswers/). Where there is nothing but words to give, iOS opens the field at once
            for (name, title, says, state) in [("command", "Summer promo", ["-movflags", "Allow", "Don't allow"], nil),
                                               ("film", "Bee dance", ["Does she stay in the middle this time?", "What should change?"], "notice-film"),
                                               ("question", "Title ideas", ["Which title should I set on the poster?", "Low Water", "The Last Ferry", "Slack Tide"], "notice-question"),
                                               ("permission", "Summer promo", ["winget install ffmpeg", "Allow", "Don't allow"], "notice-permission")] as [(String, String, [String], String?)] {
                XCUIDevice.shared.press(.home)
                w.app.activate()
                try w.step("Another one comes, and one holds it", "It opens, with all that is asked and what one can answer", on: w.phone, within: 12, state: state) {
                    try w.tell("!ring \(name) 1")
                    guard let one = w.banner(title) else { throw Trouble("no notification came") }
                    one.press(forDuration: 1.5)
                    w.rest(1.5)
                } why: { s in says.first { !s.has($0) && !w.offers($0) }.map { "“\($0)” isn't there" } }
            }
            // On its side the phone has no room for all of the longer command, and what one hasn't seen one can't allow
            XCUIDevice.shared.press(.home)
            w.app.activate()
            try w.step("The phone lies on its side, and the longer command comes", "It says that it goes on, and can be refused there and not allowed", on: w.phone, within: 12) {
                XCUIDevice.shared.orientation = .landscapeLeft
                w.rest(1)
                try w.tell("!ring command 1")
                guard let one = w.banner("Summer promo") else { throw Trouble("no notification came") }
                one.press(forDuration: 1.5)
                w.rest(2.5)
            } why: { _ in !w.says("The command is longer than what fits here") ? "it doesn't say that the command is longer" : !w.offers("Don't allow") ? "“Don't allow” isn't there" : w.offers("Allow") ? "“Allow” is there" : nil }
            XCUIDevice.shared.orientation = .portrait
            XCUIDevice.shared.press(.home)
            w.app.activate()
            try w.step("One comes while the phone is locked", "It stands on the lock screen", on: w.phone, within: 15, state: "notice-lock") {
                try w.tell("!ring second 6")
                try w.locks()
                w.rest(4)
            } why: { $0.lacks("Night tram") }
            XCUIDevice.shared.press(.home)
            w.tries("notice-service") {
                try w.step("Apple's own way brings one (simctl push)", "The words that stand there until the app has opened it: a simulator never does that", on: w.phone, within: 12, state: "notice-service") {
                    try w.mac("push film")
                } why: { $0.lacks("Something waits for you") }
            }
        }
    }

    @MainActor func testShare() {
        Walk(self).goes { w in
            try w.starts("films", "The app has been open once") { $0.lacks("Three things wait for you") }
            w.tries("share") {
                let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
                try w.step("Open Photos, and a photo in it", "A button that shares it", on: photos, within: 20) {
                    photos.launch()
                    // What is new in it stands before them sooner or later
                    try w.touches(.image, "Photo", in: photos, past: ["Continue", "Not Now", "Get Started"], within: 32)
                } why: { s in s.button("Share") ? nil : "there is no “Share”" }
                try w.step("Press “Share”, and go through the apps", "Ensemble is among them", on: photos) {
                    try w.find("Share", in: photos).tap()
                    w.rest(3)
                    for _ in 0..<4 {
                        guard let seen = try? Seen(photos), !seen.has("Ensemble"), let app = ["Reminders", "Messages", "Mail", "More"].lazy.compactMap({ seen.place(of: .any, $0) }).first else { break }
                        let row = photos.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: photos.frame.width * 0.85, dy: app.midY))
                        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: photos.frame.width * -0.7, dy: 0)))
                        w.rest(1)
                    }
                } why: { $0.lacks("Ensemble") }
                try w.step("Press Ensemble", "What it is for, and where it should go", on: photos, within: 20, state: "share") { try w.touches(.any, "Ensemble", in: photos) } why: { $0.lacks("Where should it go?") }
            }
            XCUIDevice.shared.press(.home)
        }
    }

    @MainActor func testWidgets() {
        Walk(self).goes { w in
            try w.starts("films", "Three things wait") { $0.lacks("Three things wait for you") }
            w.tries("widget-home") {
                try w.step("Hold the home screen", "It can be changed", on: w.phone, within: 6) {
                    XCUIDevice.shared.press(.home)
                    w.rest(1.5)
                    w.phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2)
                } why: { s in s.button("Edit") ? nil : s.lacks("Edit") }
                try w.press("Edit", in: w.phone, "What can be changed", on: w.phone) { $0.lacks("Add Widget") }
                try w.press("Add Widget", in: w.phone, "All widgets, and a field to look for one", on: w.phone, within: 15) { $0.lacks("Search Widgets") }
                try w.step("Look for Ensemble", "Its widget", on: w.phone, within: 12) {
                    let field = w.phone.searchFields.firstMatch
                    field.tap()
                    field.typeText("Ensemble")
                    w.rest(1)
                    w.phone.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Ensemble' AND elementType IN %@", [XCUIElement.ElementType.cell, .button, .staticText].map(\.rawValue) as NSArray)).firstMatch.tap()
                } why: { $0.lacks("What waits for you") }
                try w.step("Add it", "It is on the home screen, and says where one learns what waits", on: w.phone, within: 12) {
                    try w.touches(.button, "Add Widget", in: w.phone)
                    w.rest(1.5)
                    if let done = try? w.find("Done", in: w.phone, within: 3) { done.tap() }
                } why: { $0.lacks("Open Ensemble to see what waits") ?? $0.still("Add Widget", "Search Widgets") }
                try w.step("Open Ensemble, and go home again", "How much waits", on: w.phone, within: 15, state: "widget-home") {
                    w.app.activate()
                    w.rest(4)
                    XCUIDevice.shared.press(.home)
                } why: { $0.lacks("Three things wait for you") }
            }
            w.cannot("widget-lock", "Not tried: iOS adds one only in its own editor of the lock screen. Look on a real phone.")
        }
    }

    @MainActor func testControl() {
        Walk(self).goes { w in
            try w.starts("films", "The app has been open once") { $0.lacks("Three things wait for you") }
            w.tries("control") {
                try w.step("Draw Control Center down", "Its buttons", on: w.phone) {
                    XCUIDevice.shared.press(.home)
                    let from = w.phone.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.005))
                    from.press(forDuration: 0.1, thenDragTo: w.phone.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.6)))
                } why: { s in s.has("Wi-Fi") || s.has("Airplane") || s.has("Flashlight") ? nil : s.lacks("Airplane") }
                try w.step("Hold an empty place, and add a control", "All controls, and a field to look for one", on: w.phone, within: 12) {
                    w.phone.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)).press(forDuration: 1.5)
                    try w.find("Add a Control", begins: true, in: w.phone).tap()
                } why: { s in s.has("Search") ? nil : s.lacks("Search") }
                try w.step("Look for Ensemble", "Its control, a new chat that is spoken", on: w.phone, within: 12, state: "control") {
                    let field = w.phone.searchFields.firstMatch
                    field.tap()
                    field.typeText("Ensemble")
                } why: { $0.lacks("New chat") }
            }
            XCUIDevice.shared.press(.home)
        }
    }

    @MainActor func testSpeaking() {
        Walk(self).goes { w in
            try w.starts("films", at: Walk.draft("bee", "film"), "A film's draft") { $0.lacks("Approve") }
            guard (try? w.find("Speak a note", within: 4)) != nil else { return w.cannot("speaking", "The simulator can't write down what is said, and the app offers it only where it can.") }
            w.tries("speaking") {
                try w.step("Press “Speak a note”, and allow the microphone", "How it is done, or that the language isn't there yet", within: 1) {
                    try w.find("Speak a note").tap()
                    if !w.answers("Allow") { w.answers("OK", within: 1) }
                    w.rest(1.5)
                } why: { $0.lacks("Speak a note") }
                // It may take iOS a while to have the language
                for _ in 0..<4 where !w.hears {
                    w.rest(6)
                    try w.find("Speak a note").tap()
                    w.rest(1)
                }
                try w.looks("It listens", within: 0, state: "speaking") { _ in w.hears ? nil : "it doesn't listen. Why, stands over the button in the picture" }
            }
        }
    }
}

private extension Walk {
    /// While the microphone is on, the button says so
    var hears: Bool { (try? Seen(app))?.value(of: "Speak a note") == "Listening" }
}
