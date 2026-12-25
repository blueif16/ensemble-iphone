import SwiftUI
#if os(iOS)
import BackgroundTasks
#endif

/// What the person answered, wrote or approved while its computer couldn't be reached goes out by itself, also when nobody opens the app: iOS starts it for some
/// seconds when it suits it, after a quarter of an hour or after some hours. It is asked to only while something waits.
enum Later {
    private static func waits(_ phone: Phone) -> [Entry] { phone.outbox.list.filter { $0.error == nil && !phone.outbox.left($0) } }

    #if os(iOS)
    /// As `BGTaskSchedulerPermittedIdentifiers` in the Info.plist has it
    fileprivate static var name: String { "\(Bundle.main.bundleIdentifier ?? "").later" }

    static func asks(_ phone: Phone) {
        guard !waits(phone).isEmpty else { return BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: name) }
        let its = BGAppRefreshTaskRequest(identifier: name)
        its.earliestBeginDate = .now + 15 * 60
        try? BGTaskScheduler.shared.submit(its) // the person can turn it off in the phone's settings: then it goes when the app is opened
    }
    #else
    static func asks(_ phone: Phone) {}
    #endif

    /// iOS gives it half a minute. In a task of its own: in one that iOS cancels nothing would wait any more, and all would spin until it is over
    static func goes(_ phone: Phone) async {
        await Task {
            let until = ContinuousClock.now + Notify.answersIn
            await phone.briefly(within: Notify.answersIn) {
                while waits(phone).contains(where: { !phone.outbox.whose($0).off }), !phone.isOffline, .now < until { try? await Task.sleep(for: .milliseconds(100)) }
            }
            asks(phone)
        }.value
    }
}

extension Scene {
    /// What waits on this phone goes when iOS lets it.
    func goesLater(_ phone: Phone) -> some Scene {
        #if os(iOS)
        backgroundTask(.appRefresh(Later.name)) { await Later.goes(phone) }
        #else
        self
        #endif
    }
}
