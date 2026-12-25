import SwiftUI
#if os(iOS)
import UIKit

func copy(_ words: String) { UIPasteboard.general.string = words }

/// "iPhone" or "iPad", for the computers' list of devices
var phoneName: String { UIDevice.current.model }

/// The system lets the app go on for a few seconds after it has left the front, until `work` is done
func inTheBackground(_ work: @escaping () async -> Void) {
    var id = UIBackgroundTaskIdentifier.invalid
    func end() {
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
    id = UIApplication.shared.beginBackgroundTask(withName: nil) { end() }
    Task {
        await work()
        if id != .invalid { end() }
    }
}

/// This app's own page in the phone's Settings
func openSettings() {
    if let there = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(there) }
}

/// This app's notifications in the phone's Settings
func openNotificationSettings() {
    if let there = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(there) }
}

extension View {
    /// Only digits are typed here
    func digitKeys() -> some View { keyboardType(.numberPad) }
}
#else
import AppKit

func copy(_ words: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(words, forType: .string)
}
var phoneName: String { "iPhone" }
func inTheBackground(_ work: @escaping () async -> Void) { Task { await work() } }
func openSettings() {}
func openNotificationSettings() {}

extension View {
    func digitKeys() -> some View { self }
}
#endif
