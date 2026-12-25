import Foundation

/// What became of a part that was to go up. It is called by the end of its address, `FILE/3`.
nonisolated enum Carried: Sendable {
    /// So many bytes of it have gone
    case sent(String, Int)
    /// With the service's status, or none when it didn't come through
    case ended(String, Int?)
    /// iOS has said all that happened while the app was closed
    case all
}

/// Puts the parts of files up: `Carrier`, or a pretended one in a trial
protocol Carries: AnyObject {
    var heard: ((Carried) -> Void)? { get set }
    /// iOS has started the app behind the others, or let it go on there
    var woke: (() async -> Void)? { get set }
    /// `atOnce`: by the app itself, which has to stay awake for it. Else iOS does it, also when the app is closed
    func put(_ file: URL, _ request: URLRequest, atOnce: Bool)
    /// Those under way
    func names() async -> Set<String>
    /// Whether the app itself is at it
    var isBusy: Bool { get }
    /// The app sleeps: what it is at itself goes over to iOS
    func leave()
    func stop(_ file: String)
}

/// iOS puts them up in a process of its own, so a film of an hour is on its way while the phone is in a pocket. What is begun in front goes at once; what is
/// begun behind the others goes when it suits iOS, which can take hours, so little of it the app sends itself then. If the person swipes the app away iOS ends
/// it all, and it goes on at the next opening.
final class Carrier: Carries {
    /// iOS knows the session by one name, and an app may have it once
    static let shared = Carrier()

    var heard: ((Carried) -> Void)?
    var woke: (() async -> Void)?
    private let ear = SessionEar()
    private let bell = Bell()
    private var own: [String: (task: URLSessionTask, file: URL, request: URLRequest)] = [:]

    private lazy var behind: URLSession = {
        let its = URLSessionConfiguration.background(withIdentifier: "\(Bundle.main.bundleIdentifier ?? PRODUCT).files")
        its.httpShouldSetCookies = false
        return URLSession(configuration: its, delegate: ear, delegateQueue: nil)
    }()
    private lazy var now: URLSession = {
        let its = URLSessionConfiguration.ephemeral
        its.httpShouldSetCookies = false
        return URLSession(configuration: its, delegate: ear, delegateQueue: nil)
    }()

    private init() {
        Task {
            for await its in ear.events {
                if case .ended(let name, _) = its { own[name] = nil }
                if case .all = its { bell.ring() } else { heard?(its) }
            }
        }
    }

    func put(_ file: URL, _ request: URLRequest, atOnce: Bool) {
        let task = (atOnce ? now : behind).uploadTask(with: request, fromFile: file)
        if atOnce, let name = SessionEar.name(task) { own[name] = (task, file, request) }
        task.resume()
    }

    func names() async -> Set<String> {
        Set(await behind.allTasks.compactMap(SessionEar.name)).union(own.keys)
    }

    var isBusy: Bool { !own.isEmpty }

    func leave() {
        let all = own.values
        own = [:]
        for its in all {
            its.task.cancel()
            put(its.file, its.request, atOnce: false)
        }
    }

    func stop(_ file: String) {
        for name in own.keys where name.hasPrefix("\(file)/") { own.removeValue(forKey: name)?.task.cancel() }
        Task { for task in await behind.allTasks where SessionEar.name(task)?.hasPrefix("\(file)/") == true { task.cancel() } }
    }

    /// iOS wants the app for one of these sessions (`Delegate`), and takes it to be done when this comes back
    func woken(_ session: String) async {
        if session == Handed.session {
            // The share sheet's: it was only to start the app, and what it fetched isn't wanted
            let its = URLSessionConfiguration.background(withIdentifier: session)
            its.sharedContainerIdentifier = Handed.group
            URLSession(configuration: its, delegate: ear, delegateQueue: nil).finishTasksAndInvalidate()
        } else {
            _ = behind // tells what happened, now that it is there
            await bell.next(within: .seconds(10))
        }
        await woke?()
    }
}

/// Hears the sessions. All that they say is taken one after the other.
nonisolated private final class SessionEar: NSObject, URLSessionTaskDelegate {
    let events: AsyncStream<Carried>
    private let say: AsyncStream<Carried>.Continuation

    override init() {
        (events, say) = AsyncStream.makeStream()
        super.init()
    }

    static func name(_ task: URLSessionTask) -> String? { task.originalRequest?.url?.pathComponents.suffix(2).joined(separator: "/") }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        if let name = Self.name(task) { say.yield(.sent(name, Int(totalBytesSent))) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard task is URLSessionUploadTask, let name = Self.name(task), (error as? URLError)?.code != .cancelled else { return }
        say.yield(.ended(name, error == nil ? (task.response as? HTTPURLResponse)?.statusCode : nil))
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) { say.yield(.all) }
}
