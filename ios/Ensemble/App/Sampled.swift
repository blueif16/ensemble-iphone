#if DEBUG
import SwiftUI

/// The app filled with `Phone.sample` instead of a connection, and with nobody signed in: for pictures of it in a simulator (ios/dev/ci/pictures.mjs), which
/// starts it with SAMPLE=FILE in its environment. The page it shows is the address that stands in FILE ("#/chats"), and as soon as another stands there, that
/// one; in FILE.open it says which it has opened. An app in a simulator reads and writes the Mac's own disk.
struct Sampled: View {
    static let file = ProcessInfo.processInfo.environment["SAMPLE"]

    let file: String
    @State private var ways = Ways()

    var body: some View {
        MainView(code: .constant(nil)).asksBeforeLeaving()
            .environment(Phone.sample).environment(Self.nobody).environment(ways)
            .task {
                var open = ""
                while !Task.isCancelled {
                    if let now = try? String(contentsOfFile: file, encoding: .utf8), now != open, let way = Way(now) {
                        ways.open(way)
                        if way == .join { ways.go(way) } // no link leads there
                        open = now
                        try? now.write(toFile: "\(file).open", atomically: true, encoding: .utf8)
                    }
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
    }

    // The service isn't asked: port 9 answers nothing
    private static let nobody: SignedIn = {
        let folder = URL.temporaryDirectory.appending(path: "ensemble-sample-account")
        AccountFolder(folder)[.logins] = ["apple", "google", "github"]
        let its = SignedIn(service: AccountService(at: URL(string: "http://127.0.0.1:9")!), safe: NoSafe(), folder: folder, withdrawn: { _ in false })
        its.wake()
        return its
    }()
    private struct NoSafe: Safe {
        func get() -> String? { nil }
        func put(_ session: String?) {}
    }
}
#endif
