#if DEBUG && os(iOS)
@preconcurrency import ActivityKit
import Foundation

/// The lock screen of a simulator, without Apple between: nobody is asked for an address, and what a computer would send there the app puts there itself
/// (Sampled.swift)
final class SampledLive: LiveParts {
    private let its = AppleLive()

    var folder: LiveFolder? { its.folder }
    var may: Bool { its.may }
    func begin(_ news: @escaping () async -> Void) { its.begin(news) }
    var runs: [(run: String, address: String?)] { its.runs }
    func end(_ runs: [String]?) async { await its.end(runs) }
    let address: String? = "https://sample.invalid/lock-screen"
    func start() async -> String { address! }
    func widget() async throws -> (stands: Bool, address: String?) {
        let now = try await its.widget()
        return (now.stands, now.stands ? "https://sample.invalid/widget" : nil)
    }
    func isOpen() async -> Bool { await its.isOpen() }
    func reload() { its.reload() }

    /// An agent on the lock screen: `works`, `yours`, `over`. Sealed as its computer would do it
    static func shows(_ how: String) {
        guard let keys = LiveFolder.shared?.keys, let stands = AgentRun.Stands(rawValue: how) else { return }
        let now = Date.now.timeIntervalSince1970, chat = Way.chat("\(Sample.studio)/\(stands == .yours ? "bee" : "appify")").text
        let run = AgentRun(
            title: stands == .yours ? "Bee dance" : "Appify launch", is: stands, now: stands == .yours ? "Does she stay in the middle this time?" : stands == .works ? "Rendering clip 10" : nil,
            step: stands == .works ? "Clips" : nil, done: stands == .works ? 9 : nil, of: stands == .works ? 14 : nil, since: now - 1320, open: chat, at: now)
        guard let sealed = keys.seal(run, .run, "sample") else { return }
        let content = ActivityContent(state: RunAttributes.ContentState(sealed: sealed), staleDate: nil)
        if let one = Activity<RunAttributes>.activities.first {
            Task { await one.update(content) }
        } else {
            do { _ = try Activity.request(attributes: RunAttributes(run: "sample"), content: content) } catch { faults.error("the sample's agent doesn't come to the lock screen: \(error)") }
        }
    }
}
#endif
