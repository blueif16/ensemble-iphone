import UIKit
import XCTest

/// Uses the app as a person does, and writes down how it went: what was pressed, whether what a person expects then was there, and a picture. It runs in a
/// simulator beside the app and takes hold of it only from outside. The app has the sample's computers (App/Sampled.swift), so no service is behind any of it.
///
/// WALK is a folder on the Mac, given to it by ios/dev/ci/walk.mjs, which makes a page of what lies there afterwards: NAME.jsonl, a line for each thing done,
/// and the pictures. The names of the ways and of the states are in ios/dev/ci/ways.mjs.
@MainActor final class Walk {
    let app = XCUIApplication()
    /// What isn't the app's: the home screen, the lock screen, notifications and iOS's own questions
    let phone = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private let name: String
    private let folder = ProcessInfo.processInfo.environment["WALK"] ?? NSTemporaryDirectory()
    /// Where the app reads what it shall show (SAMPLE)
    private var file: String { "\(folder)/app" }
    private var lines = "", pictures = 0, sent = 0, bad: [String] = []
    /// What is done now is iOS's and not the app's
    private var isOfiOS = false

    /// It can't go on: what comes next isn't there to be pressed. That is written down already
    private struct Stuck: Error {}

    /// The way is called as its test is
    init(_ test: XCTestCase) { name = String((test.name.split(separator: " ").last ?? "").dropLast().trimmingPrefix("test")) }

    /// All of the way. Whatever wasn't as it should be is said at the end once more, so that Xcode knows it too
    func goes(_ way: (Walk) throws -> Void) {
        Trouble.said = []
        write(["begins": true])
        do { try way(self) } catch { if !(error is Stuck) { fails("The way ended early", "\(error)") } }
        if XCUIDevice.shared.orientation != .portrait { XCUIDevice.shared.orientation = .portrait }
        app.terminate()
        write(["ends": true])
        if !bad.isEmpty { XCTFail(bad.joined(separator: "\n")) }
    }

    // ---------- starting it ----------

    /// The app anew, with what the computers have in this scene (Core/Sample.swift). `letters`: how large they are, by UIKit's name for it
    func starts(_ scene: String = "", at address: String? = nil, letters: String? = nil, _ sees: String, state: String? = nil, _ why: (Seen) -> String?) throws {
        app.terminate()
        for end in ["", ".open", ".heard", ".rings"] { try? FileManager.default.removeItem(atPath: file + end) }
        app.launchEnvironment = ["SAMPLE": file, "SCENE": scene]
        app.launchArguments = letters.map { ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\($0)"] } ?? []
        try step("The app starts" + (scene.isEmpty ? "" : ", “\(scene)”"), sees, within: 20, state: state) {
            app.launch()
            if let address { try tell(address) }
        } why: { why($0) }
    }

    /// To the app: an address, or something that happens elsewhere (App/Sampled.swift)
    func tell(_ words: String) throws {
        sent += 1
        let text = words.hasPrefix("!") ? "\(words) \(sent)" : words
        // The same twice would be no news
        if read(file) == text { try tell("!again") }
        try text.write(toFile: file, atomically: true, encoding: .utf8)
        guard until(20, { read("\(file).open") == text }) else { throw Trouble("the app didn't take “\(text)”") }
    }

    private func read(_ file: String) -> String? { try? String(contentsOfFile: file, encoding: .utf8) }

    /// The same pages as the app's own (App/Way.swift)
    static func chat(_ id: String, on computer: String = "5a") -> String { "#/chat/" + String(repeating: computer, count: 16) + "%2F" + id }
    static func draft(_ chat: String, _ step: String) -> String { "\(self.chat(chat))/step/\(step)" }

    // ---------- what a person does ----------

    /// Presses it, and looks whether what they expect is there then. `begins`: its name goes on after that. `below`: they scroll until it is there
    func press(_ name: String, begins: Bool = false, is kind: XCUIElement.ElementType = .button, below: Bool = false, in other: XCUIApplication? = nil, for seconds: Double = 0,
               _ sees: String, on seen: XCUIApplication? = nil, within: Double = 8, state: String? = nil, why: (Seen) -> String?) throws {
        try step("\(seconds > 0 ? "Hold" : "Press") “\(name)”", sees, on: seen, within: within, state: state, {
            let one = try find(name, begins: begins, is: kind, below: below, in: other ?? app)
            // A switch turns only where it is drawn, at the end of its line
            if seconds > 0 { one.press(forDuration: seconds) } else if kind == .switch { one.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap() } else { one.tap() }
        }, why: why)
    }

    func type(_ words: String, in field: String, _ sees: String, state: String? = nil, why: (Seen) -> String?) throws {
        try step("Type “\(words)”", sees, state: state, {
            let one = try self.field(field)
            one.tap()
            guard until(6, { app.keyboards.firstMatch.exists }) else { throw Trouble("the field “\(field)” doesn't take the keyboard") }
            one.typeText(words)
        }, why: why)
    }

    /// Which leads to the beginning of a page, in every app
    func tapsClock(_ sees: String, why: (Seen) -> String?) throws {
        try step("Tap the clock", sees, on: app, {
            phone.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.02)).tap()
            rest(1.5)
        }, why: why)
    }

    /// A link that somebody taps in another app
    func link(_ address: String, _ sees: String, state: String? = nil, why: (Seen) -> String?) throws {
        try step("Open the link ensemble:/\(address)", sees, within: 15, state: state, {
            XCUIDevice.shared.system.open(URL(string: "ensemble:/\(address)")!)
            // iOS may ask first
            let ask = phone.buttons["Open"]
            if ask.waitForExistence(timeout: 2) { ask.tap() }
        }, why: why)
    }

    /// Presses the middle of what has this in its name, wherever that is drawn. XCTest says of nothing on a page of iOS's own inside another app that it can be
    /// pressed, and that is how the photos and the apps one shares with are shown. `past`: buttons that lead there, wherever one of them comes up
    func touches(_ kind: XCUIElement.ElementType, _ name: String, in other: XCUIApplication? = nil, past: [String] = [], within seconds: Double = 20) throws {
        let at = other ?? app
        var was: CGRect?, found: CGRect?
        _ = until(seconds) {
            let seen = try? Seen(at)
            if let first = past.first(where: { seen?.button($0) == true }) {
                at.buttons[first].tap()
                return false
            }
            let now = seen?.place(of: kind, name)
            if now != nil, now == was { found = now }
            was = now
            return found != nil
        }
        guard let found else { throw Trouble("there is no “\(name)” to press") }
        at.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: found.midX, dy: found.midY)).tap()
    }

    /// Nothing is done, only looked
    func looks(_ sees: String, on seen: XCUIApplication? = nil, within: Double = 8, state: String? = nil, why: (Seen) -> String?) throws {
        try step("Look", sees, on: seen, within: within, state: state, {}, why: why)
    }

    /// Whatever else is done. `on`: whose screen is looked at then
    func step(_ did: String, _ sees: String, on seen: XCUIApplication? = nil, within seconds: Double = 8, state: String? = nil, _ does: () throws -> Void, why: (Seen) -> String?) throws {
        let from = Date()
        do { try does() } catch {
            fails(did, "\(error)", sees: sees, on: seen, state: state)
            throw Stuck()
        }
        var last: String? = "nothing was seen"
        _ = until(seconds) {
            guard let now = try? Seen(seen ?? app) else {
                last = app.state == .notRunning ? "the app ended here" : "what is on the screen couldn't be read"
                return app.state == .notRunning
            }
            last = why(now)
            return last == nil
        }
        rest(0.7) // what moves comes to its place
        if let last { return fails(did, last, sees: sees, on: seen, state: state) }
        write(["did": did, "sees": sees, "ok": true, "picture": picture(), "state": state, "took": Date().timeIntervalSince(from).rounded()])
    }

    /// Pictures of what moves, one right after the other, since a press
    func moves(_ name: String, _ sees: String, state: String) throws {
        let one = try find(name)
        one.tap()
        let all = (0..<10).map { _ in
            defer { rest(0.05) }
            return picture()
        }
        write(["did": "Press “\(name)”", "sees": sees, "ok": true, "pictures": all, "state": state])
    }

    /// Pushes what is so called a little to one side
    func pushes(_ name: String, by width: Double, _ sees: String, state: String, why: (Seen) -> String?) throws {
        try step("Push “\(name)” to the \(width < 0 ? "left" : "right")", sees, state: state, {
            let from = try find(name, begins: true).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: width, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.1)
        }, why: why)
    }

    /// One of the states can't be had here, and why
    func cannot(_ state: String, _ why: String) { write(["state": state, "cannot": why]) }

    /// What isn't the app's and may look different with every iOS: when it goes wrong the state has no picture, and the app isn't at fault
    func tries(_ state: String, _ what: () throws -> Void) {
        let had = bad
        isOfiOS = true
        do { try what() } catch { if !(error is Stuck) { fails("What iOS shows", "\(error)", state: state) } }
        if bad.count > had.count { cannot(state, "This way through iOS's own pages didn't get there: \(bad.last!)") }
        (bad, isOfiOS) = (had, false)
    }

    // ---------- what iOS and the Mac do ----------

    /// Answers what iOS asks, where it does
    @discardableResult func answers(_ button: String, within seconds: Double = 6) -> Bool {
        let one = phone.buttons[button]
        guard one.waitForExistence(timeout: seconds) else { return false }
        one.tap()
        return true
    }

    /// The notification with these words
    func banner(_ words: String, within seconds: Double = 12) -> XCUIElement? {
        let all = phone.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'NotificationShortLookView' AND label CONTAINS %@", words))
        return all.firstMatch.waitForExistence(timeout: seconds) ? all.firstMatch : nil
    }

    /// Whether a notification that is open has this button, or says these words. `Seen` has nothing of it: `snapshot()` ends at the banner behind it, and the
    /// description of the same screen has all
    func offers(_ button: String) -> Bool { opened { $0.contains(" Button, ") && $0.contains("label: '\(button)'") } }
    func says(_ words: String) -> Bool { opened { $0.contains(" StaticText, ") && $0.contains(words) } }
    private func opened(_ line: (Substring) -> Bool) -> Bool { phone.debugDescription.split(separator: "\n").contains(where: line) }

    /// Off, and on again: then the lock screen is there
    func locks() throws {
        // XCUIDevice has it, and Apple hasn't written of it
        let lock = NSSelectorFromString("pressLockButton")
        guard XCUIDevice.shared.responds(to: lock) else { throw Trouble("this Xcode has no way to press the lock button") }
        for _ in 0..<2 {
            XCUIDevice.shared.perform(lock)
            rest(1.5)
        }
    }

    /// What only the Mac can do to the simulator (ios/dev/ci/walk.mjs)
    func mac(_ wish: String) throws {
        sent += 1
        let at = "\(folder)/wishes/\(name)-\(sent)"
        try wish.write(toFile: at, atomically: true, encoding: .utf8)
        guard until(40, { read("\(at).done") != nil }), let said = read("\(at).done") else { throw Trouble("the Mac didn't do “\(wish)”") }
        if !said.isEmpty { throw Trouble(said) }
    }

    func rest(_ seconds: Double) { RunLoop.current.run(until: Date() + seconds) }

    // ---------- what the computers were asked ----------

    private var heard: [[String: Any]] {
        (read("\(file).heard") ?? "").split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }

    /// Whether a computer was asked this last, and with these. Else what is wrong
    func asked(_ what: String, _ with: [String: String] = [:], of computer: String? = nil) -> String? {
        guard let its = heard.last(where: { $0["what"] as? String == what }) else { return "no computer was asked “\(what)”" }
        let got = its["with"] as? [String: Any] ?? [:]
        let wrong = with.filter { (got[$0.key] as? String) != $0.value }.map { "\($0.key) was “\(got[$0.key] ?? "nothing")” and not “\($0.value)”" }
        let to = its["to"] as? String ?? ""
        return (wrong.sorted() + (computer == nil || computer == to ? [] : ["it went to \(to) and not to \(computer!)"])).first.map { "“\(what)”: \($0)" }
    }
    /// Whether this was ever asked for with these words in it
    func everAsked(_ what: String, _ words: String) -> Bool {
        heard.contains { $0["what"] as? String == what && "\($0["with"] ?? "")".contains(words) }
    }

    // ---------- the order ----------

    /// What is read out on the page in front, one after the other, as iOS hands it to who reads it
    func reads(_ page: String) throws { write(["order": page, "items": try Seen(app).inOrder, "picture": picture()]) }

    // ---------- finding ----------

    /// It is there, can be pressed, and has come to rest
    func find(_ name: String, begins: Bool = false, is kind: XCUIElement.ElementType = .button, below: Bool = false, in other: XCUIApplication? = nil, within seconds: Double = 8) throws -> XCUIElement {
        let at = other ?? app, all = at.descendants(matching: kind).matching(NSPredicate(format: begins ? "label BEGINSWITH %@" : "label == %@", name))
        var found: XCUIElement?, there = false, turns = 0
        _ = until(below ? 40 : seconds) {
            there = false
            for i in 0..<min(all.count, 8) {
                let one = all.element(boundBy: i)
                guard one.exists else { continue }
                there = true
                guard one.isHittable, one.isEnabled else { continue }
                let was = one.frame
                rest(0.15)
                if one.exists, one.frame == was { found = one; return true }
            }
            if below, turns < 12 {
                turns += 1
                at.swipeUp(velocity: .slow)
                rest(0.4)
            }
            return false
        }
        if let found { return found }
        throw Trouble(there ? "“\(name)” is there and can't be pressed" : "there is no “\(name)” to press")
    }

    /// Which of these buttons isn't whole on the screen, or lies under something
    func hides(_ names: String...) -> String? {
        let screen = app.frame
        return names.first { name in
            !app.buttons.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.contains { $0.isHittable && screen.contains($0.frame) }
        }
        .map { "“\($0)” isn't there to be pressed" }
    }

    /// What stands closer under words than their own lines do, by the letters that are on the screen. Where iOS says that two texts lie has the room in it that their
    /// letters are drawn in, and a finger's room round a button, so there they overlap though they stand well apart
    func crowds(_ lower: String, under upper: String, _ seen: Seen) -> String? {
        guard let above = seen.words(upper), let below = seen.words(lower) else { return seen.lacks(upper, lower) }
        guard let its = XCUIScreen.main.screenshot().image.cgImage else { return "there is no picture of the screen" }
        let scale = CGFloat(its.width) / app.frame.width, middle = (above.maxY + below.minY) / 2
        // At the end of a line may be an icon
        let left = max(above.minX, below.minX), both = CGRect(x: left, y: above.minY, width: min(above.maxX, below.maxX) - left, height: below.midY - above.minY)
        let paper = its.paper(in: both.divided(atDistance: both.width / 2, from: .minXEdge).slice.applying(CGAffineTransform(scaleX: scale, y: scale)))
        guard let i = paper.firstIndex(where: { $0.contains(Int((middle - above.minY) * scale)) }) else { return "“\(lower)” lies on “\(upper)”" }
        let lines = paper[..<i].dropFirst().map(\.count).max() ?? 0
        return paper[i].count >= lines ? nil : "“\(lower)” stands \(Int(CGFloat(paper[i].count) / scale)) under “\(upper)”, whose own lines are \(Int(CGFloat(lines) / scale)) apart"
    }

    func field(_ name: String) throws -> XCUIElement {
        let kinds = [XCUIElement.ElementType.textField, .textView, .secureTextField, .searchField].map(\.rawValue)
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "elementType IN %@ AND (label == %@ OR placeholderValue == %@)", kinds as NSArray, name, name))
        guard until(8, { all.firstMatch.exists && all.firstMatch.isHittable }) else { throw Trouble("there is no field “\(name)”") }
        return all.firstMatch
    }

    private func until(_ seconds: Double, _ holds: () -> Bool) -> Bool {
        let late = Date() + seconds
        while true {
            if holds() { return true }
            if Date() >= late { return false }
            rest(0.2)
        }
    }

    // ---------- writing it down ----------

    private func picture() -> String {
        pictures += 1
        let its = "\(name)-\(String(format: "%02d", pictures)).png"
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "\(folder)/\(its)"))
        return its
    }

    private func fails(_ did: String, _ why: String, sees: String = "", on seen: XCUIApplication? = nil, state: String? = nil) {
        // XCTest's own words, where it had some
        let all = ([why] + Trouble.said).joined(separator: "\n")
        Trouble.said = []
        bad.append("\(did): \(why)")
        let its = picture(), tree = its.replacing(".png", with: ".txt")
        let shown = seen ?? (app.state == .runningForeground ? app : phone)
        try? shown.debugDescription.write(toFile: "\(folder)/\(tree)", atomically: true, encoding: .utf8)
        write(["did": did, "sees": sees, "ok": false, "why": all, "picture": its, "state": state, "tree": tree, "ios": isOfiOS ? true : nil])
    }

    // Each line is on the disk at once: whatever ends this, what was before it is there
    private func write(_ its: [String: Any?]) {
        guard let data = try? JSONSerialization.data(withJSONObject: its.compactMapValues { $0 }, options: .sortedKeys) else { return }
        lines += String(decoding: data, as: UTF8.self) + "\n"
        try? lines.write(toFile: "\(folder)/\(name).jsonl", atomically: true, encoding: .utf8)
    }
}

private extension CGImage {
    /// Which rows of a part of it have nothing on them, those that follow each other together: a row with letters is dark and light, one of paper is all the same
    func paper(in part: CGRect) -> [Range<Int>] {
        let part = part.integral, (wide, high) = (Int(part.width), Int(part.height))
        guard let its = cropping(to: part), let page = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return [] }
        page.draw(its, in: CGRect(x: 0, y: 0, width: wide, height: high))
        guard let dots = page.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        var all: [Range<Int>] = []
        for y in 0..<high {
            let row = UnsafeBufferPointer(start: dots + y * wide, count: wide)
            if row.max()! - row.min()! > 60 { continue }
            if all.last?.upperBound == y { all[all.count - 1] = all.last!.lowerBound..<y + 1 } else { all.append(y..<y + 1) }
        }
        return all
    }
}

/// Why something can't be done
struct Trouble: Error, CustomStringConvertible {
    let description: String
    init(_ words: String) { description = words }
    /// What XCTest itself found wrong since the last step
    nonisolated(unsafe) static var said: [String] = []
}

/// The tests are of this kind
class Walking: XCTestCase {
    /// What goes wrong inside a press is said at its step, and the way goes on to where it can't
    override func record(_ issue: XCTIssue) {
        Trouble.said.append(issue.compactDescription)
        super.record(issue)
    }
}

/// What the screen shows at one moment, as iOS tells those who read it out
@MainActor struct Seen {
    private struct One { let kind: XCUIElement.ElementType, says, value: String, isPicked, isOn: Bool, at: CGRect }
    /// All that is on the screen, also what lies in something else
    private var all: [One] = []
    private var screen = CGRect.zero
    /// Only what is read out by itself
    private var alone: [One] = []

    init(_ app: XCUIApplication) throws {
        let whole = try app.snapshot()
        screen = whole.frame
        gather(whole)
    }

    private mutating func gather(_ x: any XCUIElementSnapshot) {
        let seen = x.frame.intersection(screen), before = alone.count
        let isRead = [.button, .staticText, .switch, .slider, .textField, .textView, .secureTextField, .searchField, .link, .image, .toggle, .menuItem, .key].contains(x.elementType)
        let one = One(kind: x.elementType, says: x.label.isEmpty ? x.placeholderValue ?? "" : x.label, value: x.value.map { "\($0)" } ?? "", isPicked: x.isSelected, isOn: x.isEnabled, at: x.frame)
        let has = !(one.says + one.value).isEmpty && seen.width > 2 && seen.height > 2
        if has { all.append(one) }
        for inner in x.children { gather(inner) }
        // Nobody hears of the bars at the side
        guard has, !one.says.hasPrefix("Vertical scroll bar") else { return }
        if isRead {
            alone.removeSubrange(before...)
            alone.append(one)
        } else if alone.count == before, x.elementType != .application, x.elementType != .window { alone.append(one) }
    }

    func has(_ words: String) -> Bool { all.contains { $0.says.contains(words) || $0.value.contains(words) } }
    /// Exactly so called, as a button is
    func button(_ name: String) -> Bool { all.contains { $0.kind == .button && $0.says == name } }
    func picture(_ begins: String) -> Bool { all.contains { $0.kind == .image && $0.says.hasPrefix(begins) } }
    /// The whole of what something says that begins so
    func whole(_ begins: String) -> String? { all.first { $0.says.hasPrefix(begins) }?.says }
    func value(of name: String) -> String? { all.first { $0.says == name && !$0.value.isEmpty }?.value }

    /// What a person expects and doesn't find. Nil when all of it is there
    func lacks(_ words: String...) -> String? { words.first { !has($0) }.map { "“\($0)” isn't there. On the screen: \(short)" } }
    /// What should be gone
    func still(_ words: String...) -> String? { words.first(where: has).map { "“\($0)” is still there" } }
    /// Where words lie: of what is so called in several places it is the smallest one, the words themselves
    func words(_ name: String) -> CGRect? { all.filter { $0.says.contains(name) }.map(\.at).min { $0.width * $0.height < $1.width * $1.height } }
    /// What lies over something that should stand above it
    func overlaps(_ lower: String, under upper: String) -> String? {
        guard let above = words(upper), let below = words(lower) else { return lacks(upper, lower) }
        return below.minY >= above.maxY - 1 ? nil : "“\(lower)” begins at \(Int(below.minY)), and “\(upper)” ends at \(Int(above.maxY))"
    }
    /// Where something can be pressed that has this in its name: of several the one nearest to the middle, over which nothing of the page lies
    func place(of kind: XCUIElement.ElementType, _ name: String) -> CGRect? {
        all.filter { ($0.kind == kind || kind == .any) && $0.isOn && $0.says.contains(name) }.map { $0.at.intersection(screen) }
            .min { hypot($0.midX - screen.midX, $0.midY - screen.midY) < hypot($1.midX - screen.midX, $1.midY - screen.midY) }
    }
    private var short: String {
        let its = alone.filter { $0.kind != .key }.map(\.says).filter { !$0.isEmpty }.joined(separator: " | ")
        return its.count > 400 ? "\(its.prefix(400))…" : its
    }

    var inOrder: [String] {
        alone.filter { $0.kind != .key }.map { x in
            let kind = switch x.kind { case .button: "button"; case .switch, .toggle: "switch"; case .slider: "adjustable"; case .textField, .textView, .searchField, .secureTextField: "text field"; case .image: "image"; case .link: "link"; default: "" }
            return [x.says, x.value == x.says ? "" : x.value, kind, x.isPicked ? "selected" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
        }
    }
}
