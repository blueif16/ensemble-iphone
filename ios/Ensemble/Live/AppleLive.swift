#if os(iOS)
@preconcurrency import ActivityKit
import UserNotifications
@preconcurrency import WidgetKit

/// The iPhone's (LockScreen.swift says who calls what)
final class AppleLive: LiveParts {
    private typealias Its = Activity<RunAttributes>

    let folder = LiveFolder.shared
    private let leave = ActivityAuthorizationInfo()
    private var news: (() async -> Void)?
    private var watched: Set<String> = []
    private var addresses: [String: String] = [:]

    private(set) var address: String?
    private var listens = false
    private var waiting: [CheckedContinuation<String, Never>] = []

    var may: Bool { leave.areActivitiesEnabled }

    /// Before the app has finished launching: when Apple begins one from afar it wakes the app for a moment, to say where that one is reached.
    func begin(_ news: @escaping () async -> Void) {
        let isFirst = self.news == nil
        self.news = news
        guard isFirst else { return }
        Task {
            for one in Its.activities { watch(one) }
            for await one in Its.activityUpdates { watch(one) }
        }
        Task { for await _ in leave.activityEnablementUpdates { tells() } }
    }

    // iOS lets the app go on for a few seconds, and then stops it
    private func tells() { if let news { inTheBackground(news) } }

    private func watch(_ one: Its) {
        guard watched.insert(one.id).inserted else { return }
        let run = one.attributes.run
        addresses[run] = one.pushToken.map { AppleNotices.address($0) }
        Task {
            for await token in one.pushTokenUpdates {
                addresses[run] = AppleNotices.address(token)
                tells()
            }
        }
        Task { for await state in one.activityStateUpdates where state == .ended || state == .dismissed { tells() } }
        tells()
    }

    var runs: [(run: String, address: String?)] {
        Its.activities.filter { $0.activityState == .active || $0.activityState == .stale }.map { ($0.attributes.run, addresses[$0.attributes.run]) }
    }

    func end(_ runs: [String]?) async {
        for one in Its.activities where runs?.contains(one.attributes.run) != false { await one.end(nil, dismissalPolicy: .immediate) }
    }

    /// Apple is asked for it only from here on, so not before the person has turned it on.
    func start() async -> String {
        if !listens {
            listens = true
            Task { for await token in Its.pushToStartTokenUpdates { take(token) } }
            if let token = Its.pushToStartToken { take(token) }
        }
        if let address { return address }
        return await withCheckedContinuation { waiting.append($0) }
    }

    private func take(_ token: Data) {
        let now = AppleNotices.address(token)
        guard now != address else { return }
        let isOther = address != nil
        address = now
        waiting.forEach { $0.resume(returning: now) }
        waiting = []
        if isOther { tells() }
    }

    func widget() async throws -> (stands: Bool, address: String?) {
        guard try await WidgetCenter.shared.currentConfigurations().contains(where: { $0.kind == WaitsShown.widget }) else { return (false, nil) }
        return (true, await WidgetCenter.shared.currentPushInfo.map { AppleNotices.address($0.token) })
    }

    nonisolated func isOpen() async -> Bool {
        let its = await UNUserNotificationCenter.current().notificationSettings()
        return its.authorizationStatus == .authorized && its.showPreviewsSetting == .always
    }

    func reload() { WidgetCenter.shared.reloadTimelines(ofKind: WaitsShown.widget) }
}
#endif
