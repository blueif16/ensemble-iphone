import Foundation

/// What waits for the person on one computer, as it seals it for the widget, and as the app does (LockScreen.swift). Times are seconds since 1970.
nonisolated struct WaitsOn: Codable, Equatable {
    nonisolated struct Newest: Codable, Equatable {
        var title, words: String
        var open: String?
        var since: Double?
        /// As in a ring
        var picture: Ticket?
    }
    var waits: Int
    var newest: Newest?
    var at: Double
}

/// What waits as it lies in the folder, from the service or from the app
nonisolated struct WaitsKept: Codable, Equatable {
    nonisolated struct One: Codable, Equatable { let computer: String, sealed: String }
    var waits: [One]
    /// When a computer or the service said it last
    var at: Double?
}

/// What the widget shows
nonisolated struct WaitsShown: Equatable {
    /// The widget's name for iOS
    static let widget = "waits"

    /// In the list of widgets, before there is anything of the person's own: the example's (Core/ExampleThings.swift)
    static let example = WaitsShown(count: 3, newest: .init(title: W.exampleWaits, words: W.exampleAsks), isOpen: true)

    /// Nothing before anything is known
    var count: Int?
    var newest: WaitsOn.Newest?
    /// The newest one may be named while the phone is locked
    var isOpen = false

    init(count: Int? = nil, newest: WaitsOn.Newest? = nil, isOpen: Bool = false) { (self.count, self.newest, self.isOpen) = (count, newest, isOpen) }

    /// The newest one, where it may be named. `seenLocked`: iOS shows that place while the phone is locked too, so there it is as with the person's notifications
    func named(seenLocked: Bool) -> WaitsOn.Newest? { (count ?? 0) > 0 && (isOpen || !seenLocked) ? newest : nil }

    /// "Three things wait for you", and before anything is known where one learns it
    var says: String { count.map(W.waits) ?? W.openForWaits }

    /// Of each computer what was said last counts, whether the service had it or the app
    init(_ folder: LiveFolder, now: Date = .now) {
        guard let keys = folder.keys else { return }
        isOpen = keys.isOpen
        var said: [String: [WaitsOn]] = [:]
        for file in [LiveFolder.File.service, .app] {
            guard let kept: WaitsKept = folder.read(file), Self.mayStay(kept, keys, now) else { continue }
            for one in kept.waits { if let its: WaitsOn = keys.open(one.sealed, .waits, one.computer) { said[one.computer, default: []].append(its) } }
        }
        let last = said.values.compactMap { $0.max { $0.at < $1.at } }
        guard !last.isEmpty else { return }
        count = last.reduce(0) { $0 + $1.waits }
        newest = last.filter { $0.waits > 0 }.compactMap(\.newest).max { ($0.since ?? 0) < ($1.since ?? 0) }
        // The app doesn't know where the picture is read without a connection: the computer has said that
        if let its = newest, its.picture == nil { newest?.picture = said.values.joined().compactMap(\.newest).first { $0.open == its.open && $0.picture != nil }?.picture }
    }

    /// Not longer than the person keeps anything of their computers' on this phone. Without names a number has no such end
    private static func mayStay(_ kept: WaitsKept, _ keys: LiveKeys, _ now: Date) -> Bool {
        keys.days == 0 || now.timeIntervalSince1970 - (kept.at ?? 0) <= Double(keys.days) * 86400
    }

    /// Asks the service what waits by now, and puts it into the folder. Whatever comes of it, the folder is what is shown. `get`: gives what came and its status
    static func ask(_ folder: LiveFolder, _ get: (URLRequest) async throws -> (Data, Int)) async {
        guard let keys = folder.keys, let from = keys.asks else { return }
        var ask = URLRequest(url: from, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 10)
        ask.setValue("Bearer \(keys.reads)", forHTTPHeaderField: "authorization")
        // The app may have thrown this key away meanwhile
        guard let (data, status) = try? await get(ask), folder.keys?.reads == keys.reads else { return }
        switch status {
        case 200:
            guard var its = try? JSONDecoder().decode(WaitsKept.self, from: data) else { return }
            its.at = Date.now.timeIntervalSince1970
            if keys.days == 0 { its.waits = its.waits.compactMap { withoutName($0, keys) } }
            try? folder.write(.service, its)
        // This phone isn't one of the person's any more: nothing of theirs stays on its screen
        case 403: folder.clear()
        default: break
        }
    }

    /// The newest one's picture: it is read once, from where its computer has put it, and lies in the folder from then on, until another takes its place
    static func picture(_ folder: LiveFolder, _ its: Ticket?, _ get: (Ticket, URL) async throws -> Data = { try await $0.picture(at: $1) }) async -> Data? {
        guard let its, let keys = folder.keys, let at = keys.asks else { return nil }
        if let kept = folder.data(.picture).flatMap({ keys.open(data: $0, .picture, its.from) }) { return kept }
        guard let new = try? await get(its, at) else { return nil }
        // The app may have thrown this key away meanwhile
        if folder.keys?.reads == keys.reads, let sealed = keys.seal(data: new, .picture, its.from) { try? folder.write(.picture, data: sealed) }
        return new
    }

    /// The person keeps nothing on this phone: how much waits, and nothing of what
    private static func withoutName(_ one: WaitsKept.One, _ keys: LiveKeys) -> WaitsKept.One? {
        guard var its: WaitsOn = keys.open(one.sealed, .waits, one.computer) else { return nil }
        its.newest = nil
        return keys.seal(its, .waits, one.computer).map { WaitsKept.One(computer: one.computer, sealed: $0) }
    }
}
