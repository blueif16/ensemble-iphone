#if DEBUG
import SwiftUI
import UserNotifications

/// The app connected to the sample's computers (Core/Sample.swift, SampleComputer.swift) instead of anybody's, for pictures of it in a simulator and for the
/// program that uses it there as a person does (ios/dev/ci/, ios/Walk/). They start it with SAMPLE=FILE in its environment, and with SCENE for what the
/// computers have. All else is the app as it is.
///
/// The page it shows is the address that stands in FILE ("#/chats"), and as soon as another stands there, that one; in FILE.open it says which it has opened,
/// and in FILE.shown which is drawn: with much to do that is a while later.
/// What begins with "!" is something that happens elsewhere: `!film` the agent at the second film has it ready, `!ring NAME [SECONDS]` a notification comes,
/// `!run works|yours|over` how an agent stands on the lock screen. In FILE.heard is what the computers were asked, a line each, and in FILE.rings, once
/// notifications are on, each as Apple would hand it to this phone. An app in a simulator reads and writes the Mac's own disk.
enum Sampled {
    static let file = ProcessInfo.processInfo.environment["SAMPLE"]

    static let phone: Phone? = {
        guard let file else { return nil }
        #if os(iOS)
        LockScreen.parts = SampledLive()
        #endif
        let phone = Phone.sample
        var heard = ""
        Sample.home?.heard = {
            heard += "\($0.text)\n"
            try? heard.write(toFile: "\(file).heard", atomically: true, encoding: .utf8)
        }
        Sample.home?.rings = { theirs in
            let folder = URL(filePath: "\(file).rings")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, notice) in Sample.notices {
                guard let sealed = try? theirs.seal(notice) else { continue }
                // As cloud/src/apns.ts sends it
                let its: JSON = ["aps": ["alert": ["title": "Something waits for you"], "mutable-content": 1, "sound": "default"], "sealed": .string(sealed)]
                try? its.data.write(to: folder.appending(path: "\(name).apns"))
            }
        }
        #if os(iOS)
        Sample.home?.tells = { SampledLive.shows("works") }
        #endif
        return phone
    }()

    static let signedIn: SignedIn? = file == nil ? nil : SampledAccount.signedIn()

    /// Once iOS has said that the app has launched (Phone/Delegate.swift), and before a notification can lead anywhere
    static func begins() { if file != nil { Notify.notices = SampledNotices() } }

    static func follows(_ ways: Ways) async {
        guard let file else { return }
        var open = "", shown = ""
        while !Task.isCancelled {
            if let now = try? String(contentsOfFile: file, encoding: .utf8), now != open, !now.isEmpty {
                if now.hasPrefix("!") { happens(now.dropFirst().split(separator: " ").map(String.init), file) } else if let way = Way(now) {
                    ways.open(way)
                    if way == .join { ways.go(way) } // no link leads there
                }
                open = now
                try? now.write(toFile: "\(file).open", atomically: true, encoding: .utf8)
            } else if shown != open, ways.isDrawn {
                shown = open
                try? open.write(toFile: "\(file).shown", atomically: true, encoding: .utf8)
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private static func happens(_ words: [String], _ file: String) {
        switch words.first {
        case "film": Sample.home?.finishes()
        case "ring" where words.count > 1: rings(words[1], after: words.count > 2 ? Double(words[2]) : nil, file)
        #if os(iOS)
        case "run" where words.count > 1: SampledLive.shows(words[1])
        #endif
        default: break
        }
    }

    /// Without Apple: what its message holds is opened and written by the same code as in the extension (ios/Notices/), and this phone shows it
    private static func rings(_ name: String, after: Double?, _ file: String) {
        guard let its = (try? Data(contentsOf: URL(filePath: "\(file).rings/\(name).apns"))).flatMap({ JSON(data: $0) }), let sealed = its["sealed"]?.string, let notice = Notice(sealed, AppleNotices.shared.keys) else { return }
        let shown = UNMutableNotificationContent()
        shown.userInfo = ["sealed": sealed]
        notice.write(on: shown, .shared)
        var picture: URL?
        if name == "pictures", let drawn = phone?.files.drawn?("boards/stills/frame-00-at-1.2s.png") {
            picture = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
            try? drawn.write(to: picture!)
        }
        notice.offers(on: shown, picture)
        let trigger = after.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "\(name) \(UUID().uuidString)", content: shown, trigger: trigger))
    }
}

/// The phone's own notifications, without Apple between: nobody is asked for an address, so nothing of this leaves the simulator
private final class SampledNotices: Notices {
    private let its = AppleNotices.shared

    var keys: RingKeys? {
        get { its.keys }
        set { its.keys = newValue }
    }
    var waits: WaitCounts { its.waits }
    var tapped: ((String) -> Void)? {
        get { its.tapped }
        set { its.tapped = newValue }
    }
    func leave() async -> Leave { await its.leave() }
    func ask() async -> Leave { await its.ask() }
    func address() async throws -> String { "https://sample.invalid/this-phone" }
    func end() {}
    func shown() async -> [(id: String, rings: [String])] { await its.shown() }
    func say(_ notice: OwnNotice, after: Double?) { its.say(notice, after: after) }
    func take(_ ids: [String]) { its.take(ids) }
    func clear() { its.clear() }
    func badge(_ count: Int) { its.badge(count) }
}
#endif
