import UserNotifications

/// The notification extension: Apple's message has a computer's notification in it, sealed for this phone, and it is opened here before the phone shows it
/// (iphone-app.md, "Notifications"), with what can be pressed on it and the one picture it is about. One that doesn't open is shown as it came:
/// that something waits, and nothing of what.
nonisolated final class NoticeService: UNNotificationServiceExtension {
    private var showing: Showing?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler show: @escaping (UNNotificationContent) -> Void) {
        guard let shown = request.content.mutableCopy() as? UNMutableNotificationContent, let its = Notice(shown.userInfo["sealed"] as? String, .kept) else { return show(request.content) }
        its.write(on: shown, .shared)
        guard its.answer != nil else { return show(shown) }
        let showing = Showing(shown, show)
        self.showing = showing
        Task {
            // Where iOS never shows the text of one, nobody has read what they would answer
            guard await UNUserNotificationCenter.current().notificationSettings().showPreviewsSetting != .never else { return showing.now() }
            showing.change { its.offers(on: $0) }
            // Too late for it: nobody would take the file away
            if let picture = await its.picture(), !showing.change({ its.offers(on: $0, picture) }) { try? FileManager.default.removeItem(at: picture) }
            showing.now()
        }
    }

    /// Said on another thread, a moment before iOS shows it as it came: what is there by now has to do.
    override func serviceExtensionTimeWillExpire() { showing?.now() }
}

/// What the phone is to show, once, whoever says first that it is time. After that nothing in it changes.
nonisolated private final class Showing: @unchecked Sendable {
    private let lock = NSLock()
    private let shown: UNMutableNotificationContent
    private var show: ((UNNotificationContent) -> Void)?

    init(_ shown: UNMutableNotificationContent, _ show: @escaping (UNNotificationContent) -> Void) { (self.shown, self.show) = (shown, show) }

    @discardableResult func change(_ how: (UNMutableNotificationContent) -> Void) -> Bool {
        lock.withLock {
            if show != nil { how(shown) }
            return show != nil
        }
    }

    func now() {
        let show = lock.withLock {
            let show = self.show
            self.show = nil
            return show
        }
        show?(shown)
    }
}
