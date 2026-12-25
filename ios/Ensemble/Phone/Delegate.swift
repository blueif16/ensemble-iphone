import SwiftUI

// What only an app's delegate hears: that the app has launched (Notify/AppleNotices.swift, Switcher.swift), and what Apple answered. In the app:
// `@DelegateAdaptor(Delegate.self)`.
#if os(iOS)
typealias DelegateAdaptor = UIApplicationDelegateAdaptor

final class Delegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AppleNotices.shared.begin(register: application.registerForRemoteNotifications, unregister: application.unregisterForRemoteNotifications)
        Switcher.shared.begin()
        return true
    }
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) { AppleNotices.shared.registered(deviceToken) }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) { AppleNotices.shared.registered(nil) }
    /// Files are up, or something was shared (Send/Carrier.swift)
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String) async { await Carrier.shared.woken(identifier) }
}
#else
typealias DelegateAdaptor = NSApplicationDelegateAdaptor

final class Delegate: NSObject, NSApplicationDelegate {}
#endif
