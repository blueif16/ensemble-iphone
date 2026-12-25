import Foundation
import UserNotifications

/// Whether the person lets this app show notifications
nonisolated enum Leave: Sendable { case unknown, refused, given }

/// The phone's part in its notifications
protocol Notices: AnyObject {
    /// What the computers seal with; gone, nothing that comes can be read
    var keys: RingKeys? { get set }
    var waits: WaitCounts { get }
    /// Where a tap on one leads
    var tapped: ((String) -> Void)? { get set }

    func leave() async -> Leave
    /// Puts the phone's own question, once ever
    func ask() async -> Leave
    /// Registers with Apple and gives where messages for this phone go to
    func address() async throws -> String
    func end()
    /// Those that stand in the phone's list, with what they are about
    func shown() async -> [(id: String, rings: [String])]
    /// `after`: in so many seconds. One of the same id that stands there or is to come goes for it
    func say(_ its: OwnNotice, after: Double?)
    /// Those that stand there, and those to come
    func take(_ ids: [String])
    /// All of them
    func clear()
    func badge(_ count: Int)
}

/// The iPhone's (Notify.swift says who calls what)
final class AppleNotices: NSObject, Notices {
    static let shared = AppleNotices()

    private var register: (() -> Void)?, unregister: (() -> Void)?
    private var waiting: [CheckedContinuation<String, any Error>] = []
    private var before: String? // a tap that came before the app could go anywhere

    var keys: RingKeys? {
        get { .kept }
        set { RingKeys.keep(newValue) }
    }
    let waits = WaitCounts.shared

    var tapped: ((String) -> Void)? {
        didSet {
            if let before { tapped?(before) }
            if tapped != nil { before = nil }
        }
    }

    /// Something was pressed on one. The second part is called when all is done, and the app may sleep again. In place before the app has launched (EnsembleApp.swift)
    var pressed: ((Pressed, @escaping @Sendable () -> Void) -> Void)?

    private var center: UNUserNotificationCenter { .current() }

    /// Before the app has finished launching, or a tap that opens it isn't heard
    func begin(register: @escaping () -> Void, unregister: @escaping () -> Void) {
        (self.register, self.unregister) = (register, unregister)
        center.delegate = self
        center.setNotificationCategories(Set(Buttons.allCases.map(\.category)))
        Notify.notices = self
    }

    nonisolated func leave() async -> Leave {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .unknown
        case .denied: .refused
        default: .given
        }
    }

    nonisolated func ask() async -> Leave {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        return await leave()
    }

    /// The address is the one that Apple takes a message at, with the app's token in it: whoever gets one there needs nothing else to know the phone.
    /// Without a way to Apple it never comes back: neither of the delegate's two methods is called then.
    func address() async throws -> String {
        try await withCheckedThrowingContinuation {
            waiting.append($0)
            register?()
        }
    }

    /// What Apple answered: this phone's token, or nothing when it gave none.
    func registered(_ token: Data?) {
        let all = waiting
        waiting = []
        for one in all { if let token { one.resume(returning: Self.address(token)) } else { one.resume(throwing: Refused(code: "failed")) } }
    }

    /// Where Apple takes a message for this token, whatever it is for: this phone, its widget, a Live Activity (Live/AppleLive.swift)
    static func address(_ token: Data) -> String {
        #if targetEnvironment(simulator)
        let host = sandbox // it has no profile, and Apple knows simulators only there
        #else
        let host = Self.host(Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) })
        #endif
        return "https://\(host)/3/device/\(token.map { String(format: "%02x", $0) }.joined())"
    }

    private static let sandbox = "api.sandbox.push.apple.com"

    /// Apple has two places, and a token is good at its own only. Which one that is follows from what the app was signed with, and not from Debug or Release: a
    /// profile for development, as Xcode has it, says so. TestFlight's says production, and an app from the App Store has none.
    static func host(_ profile: Data?) -> String {
        // It is a property list inside of a signature
        guard let profile, let from = profile.range(of: Data("<?xml".utf8)), let to = profile.range(of: Data("</plist>".utf8), in: from.lowerBound..<profile.endIndex),
              let its = try? PropertyListSerialization.propertyList(from: profile[from.lowerBound..<to.upperBound], format: nil) as? [String: Any],
              let may = its["Entitlements"] as? [String: Any], may["aps-environment"] as? String == "development" else { return "api.push.apple.com" }
        return sandbox
    }

    func end() { unregister?() }

    nonisolated func shown() async -> [(id: String, rings: [String])] {
        await UNUserNotificationCenter.current().deliveredNotifications().map { ($0.request.identifier, $0.request.content.userInfo["rings"] as? [String] ?? []) }
    }
    /// Without a sound: the person has just had the phone in their hand
    func say(_ its: OwnNotice, after: Double?) {
        let shown = UNMutableNotificationContent()
        (shown.title, shown.body) = (its.title, its.words)
        (shown.threadIdentifier, shown.userInfo) = (Notice(its.sealed, keys)?.thread ?? "", ["sealed": its.sealed ?? ""])
        if its.isKept { shown.categoryIdentifier = Buttons.kept.rawValue }
        center.add(UNNotificationRequest(identifier: its.id, content: shown, trigger: after.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }))
    }
    func take(_ ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
    func clear() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
    func badge(_ count: Int) { center.setBadgeCount(count) }
    func tap(_ to: String) { if let tapped { tapped(to) } else { before = to } }
}

// The system takes the answer to these only on the main thread, or the app ends, and may call them on another. So their `async` forms won't do, which answer
// beside it, nor may they be the main actor's own.
extension AppleNotices: UNUserNotificationCenterDelegate {
    /// Also while the app is in front: each one is shown, as the page does it
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler shows: @escaping @Sendable (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in shows([.banner, .list, .sound, .badge]) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping @Sendable () -> Void) {
        let to = Notice.leads(response.notification.request.content.userInfo, .kept) ?? "#/", its = Pressed(response)
        Task { @MainActor in
            if let its, let pressed { return pressed(its, done) }
            tap(to)
            done()
        }
    }
}
