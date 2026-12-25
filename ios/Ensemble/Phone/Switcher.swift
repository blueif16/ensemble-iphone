import SwiftUI

/// The app's card in the app switcher once it was left: its mark on its paper, and nothing of a chat or of a number that lets a device in.
struct SwitcherPage: View {
    var body: some View { AppMark(size: 72).frame(maxWidth: .infinity, maxHeight: .infinity).background(.paper) }
}

#if os(iOS)
import UIKit

/// Lays that page over everything when the app leaves the screen, and takes it away before the app is seen again. In a window of its own, or a sheet, the
/// tray and a film in full screen would lie over it.
///
/// UIKit takes its picture right after `didEnterBackground` has been heard ("Preparing your UI to run in the background"), so nothing here may come later, as
/// SwiftUI's own phase could. Earlier the app is only inactive: covered then, it would flash under Control Center and every question of the system's. So a card
/// looked at from the app itself still shows the page, until the app is left.
final class Switcher: NSObject {
    static let shared = Switcher()

    private var window: UIWindow? // stays once it was needed: drawn already, it is there at once

    /// When the app has launched
    func begin() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(leaves), name: UIScene.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(comes), name: UIScene.willEnterForegroundNotification, object: nil)
    }

    @objc private func leaves(_ said: Notification) {
        guard let scene = said.object as? UIWindowScene else { return }
        if window?.windowScene !== scene { window = Self.over(scene) }
        window?.isHidden = false // not the key one, or a text that is being written loses its keyboard
        window?.layoutIfNeeded()
    }
    @objc private func comes(_ said: Notification) { window?.isHidden = true }

    private static func over(_ scene: UIWindowScene) -> UIWindow {
        let its = UIWindow(windowScene: scene)
        its.windowLevel = .alert + 1
        its.backgroundColor = UIColor(Color.paper)
        its.rootViewController = UIHostingController(rootView: SwitcherPage())
        return its
    }
}
#endif
