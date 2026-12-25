#if DEBUG
import Foundation
import ObjectiveC

/// The account in the sample: nobody is signed in, or somebody with a phone and two computers (`signed` in SCENE). What the app asks the service about it is
/// answered here, in the app, so nothing of it goes out.
enum SampledAccount {
    static func signedIn() -> SignedIn {
        // The app keeps its own session for these questions, made from this kind (AccountService.swift). An address that is ours is taken out before it leaves
        method_exchangeImplementations(
            class_getClassMethod(URLSessionConfiguration.self, #selector(getter: URLSessionConfiguration.ephemeral))!,
            class_getClassMethod(URLSessionConfiguration.self, #selector(URLSessionConfiguration.sampled))!)
        let folder = URL.temporaryDirectory.appending(path: "ensemble-sample-account")
        let kept = AccountFolder(folder), signed = Sample.asked.contains("signed")
        kept[.logins] = ["apple", "google", "github"]
        kept[.news] = nil
        kept[.account] = signed ? ["person": account["person"], "has": account, "heard": .number(Date.now.timeIntervalSince1970)] : nil
        return SignedIn(service: AccountService(at: URL(string: "https://\(host)")!), safe: Kept(session: signed ? String(repeating: "s", count: 43) : nil), folder: folder, withdrawn: { _ in false })
    }

    private final class Kept: Safe {
        private var session: String?
        init(session: String?) { self.session = session }
        func get() -> String? { session }
        func put(_ session: String?) { self.session = session }
    }

    nonisolated static let host = "sample.invalid"

    /// As the service has it (Account/Has.swift)
    nonisolated static let account: JSON = {
        nonisolated func at(_ days: Double) -> JSON { .number((Date.now.timeIntervalSince1970 + days * 86400) * 1000) }
        nonisolated func file(_ megabytes: Double, _ until: Double) -> JSON { ["bytes": .number(megabytes * 1e6), "until": at(until), "whole": true] }
        let (studio, laptop) = (String(repeating: "5a", count: 16), String(repeating: "7c", count: 16))
        return [
            "person": ["name": "Robin", "address": "robin@example.com", "with": ["google"], "since": at(-40)],
            "devices": [
                ["id": .string(studio), "kind": "computer", "name": "Studio", "added": at(-40), "online": true],
                ["id": .string(laptop), "kind": "computer", "name": "MacBook", "added": at(-22), "online": false, "since": at(-0.03)],
                ["id": "phone", "kind": "phone", "name": "iPhone", "added": at(-12), "online": true],
            ],
            "cloud": [
                ["writer": .string(studio), "chats": ["n": 14, "bytes": 3_400_000, "last": at(-0.01), "goes": [[at(9), 5], [at(24), 9]], "stay": 0], "files": [file(48, 6), file(212, 20), ["bytes": 31_000_000, "whole": true]]],
                ["writer": .string(laptop), "chats": ["n": 2, "bytes": 260_000, "last": at(-0.03), "goes": [[at(28), 2]], "stay": 0], "files": []],
            ],
            "limit": 2_000_000_000,
        ]
    }()

    /// Answers in the service's place
    fileprivate nonisolated final class Answers: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { request.url?.host() == host }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            let (status, its): (Int, JSON?) = switch request.url!.path() {
            case "/v1/sign-in": (200, ["open": true, "with": ["apple", "google", "github"]])
            case "/v1/account": (200, account)
            case "/v1/account/delete" where (ProcessInfo.processInfo.environment["SCENE"] ?? "").contains("login"):
                (403, ["error": ["code": "login", "words": "Nothing was deleted. Sign in once more first, so that we know it’s you."]])
            case "/v1/account/delete", "/v1/sign-out": (204, nil)
            default: (404, ["error": ["code": "failed", "words": "The sample has no answer to this."]])
            }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            if let its { client?.urlProtocol(self, didLoad: its.data) }
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

private extension URLSessionConfiguration {
    /// Under the other one's name after the exchange, so this asks for the system's own
    @objc dynamic class func sampled() -> URLSessionConfiguration {
        let its = sampled()
        its.protocolClasses = [SampledAccount.Answers.self] + (its.protocolClasses ?? [])
        return its
    }
}
#endif
