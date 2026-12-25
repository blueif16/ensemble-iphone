import AVFoundation
import Network
import Speech

/// Whether this phone can write down what the person says, in which language, and what it needs before it can. One for the whole app. The recogniser runs
/// on the phone; nothing of a voice is kept or sent. While nobody speaks it does nothing.
@Observable
final class Hearing: Hears {
    static let shared = Hearing()

    /// Until it is known that this phone has no recogniser
    private(set) var can = true
    /// The language it writes down, once that is known
    private(set) var tongue: Tongue?
    /// How much of it is here, 0…1, while iOS fetches it
    private(set) var got: Double?
    /// How loud the person speaks, 0…1
    private(set) var loud = 0.0

    /// The language is on this phone
    @ObservationIgnored private var has = false
    /// It said so and didn't hear: iOS may have cleared it away, or given its place to another app. Then it is asked for anew
    @ObservationIgnored private var isDoubtful = false
    /// The language that the person picked, by its `id`
    @ObservationIgnored private var picked: String?
    @ObservationIgnored private var fetching: (of: Tongue, how: Task<Prepared, Never>)?
    /// The last one that spoke, until the recogniser is free
    @ObservationIgnored private var last: Task<Bool, Never>?

    var asks: Bool { AVAudioApplication.shared.recordPermission == .undetermined }
    private var may: Bool { AVAudioApplication.shared.recordPermission == .granted }
    var ready: Bool { may && has }

    /// A page with the button is there: finds out what can be known without asking for anything. `picked`: what the person chose, now or earlier
    func wake(_ picked: String?) async {
        if picked != self.picked { (self.picked, has) = (picked, false) }
        if !has { await looks() }
    }

    func prepare() async -> Prepared {
        guard await AVAudioApplication.requestRecordPermission() else { return .refused }
        await looks()
        guard can else { return .never }
        guard let tongue else { return .strange(Tongue.first(Locale.preferredLanguages)) }
        return has ? .ready : await fetch(tongue)
    }

    /// Which language it is, and whether that is here
    private func looks() async {
        guard #available(iOS 26, macOS 26, *) else { return can = false }
        let all = await Recogniser.languages()
        tongue = Tongue.pick(picked, phone: Locale.preferredLanguages, newer: all.newer, older: all.older)
        if let tongue { has = await AssetInventory.status(forModules: [Recogniser(tongue).module]) == .installed && !isDoubtful }
        can = !all.newer.isEmpty || !all.older.isEmpty
    }

    /// iOS fetches a language once, for all apps
    private func fetch(_ its: Tongue) async -> Prepared {
        if let fetching, fetching.of == its { return await fetching.how.value }
        let how = Task { await fetches(its) }
        fetching = (its, how)
        let came = await how.value
        if fetching?.of == its { (fetching, got) = (nil, nil) }
        return came
    }
    private func fetches(_ its: Tongue) async -> Prepared {
        guard #available(iOS 26, macOS 26, *) else { return .never }
        if await Self.isAway() { return .away(its.name) }
        got = 0
        do {
            await holds(Locale(identifier: its.id))
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [Recogniser(its).module]) {
                let watch = request.progress.observe(\.fractionCompleted) { all, _ in
                    let share = all.fractionCompleted
                    Task { @MainActor [self] in if fetching?.of == its { got = share } }
                }
                defer { watch.invalidate() }
                try await request.downloadAndInstall()
            }
            if tongue == its { (has, isDoubtful) = (true, false) }
            return .ready
        } catch { return await Self.isAway() ? .away(its.name) : .failed(its.name) }
    }
    private static func isAway() async -> Bool {
        for await path in NWPathMonitor() { return path.status != .satisfied }
        return false
    }

    func begin() -> any Listening {
        guard #available(iOS 26, macOS 26, *), let tongue else { return Deaf() }
        let its = Listens(tongue, after: last) { loud in Task { @MainActor in Hearing.shared.loud = loud } }
        last = its.done
        Task { if await !its.done.value { (has, isDoubtful) = (false, true) } }
        return its
    }

    /// Those of the person's own languages that it can write down
    func tongues() async -> [Tongue] {
        guard #available(iOS 26, macOS 26, *) else { return [] }
        let all = await Recogniser.languages()
        return Tongue.own(phone: Locale.preferredLanguages, newer: all.newer, older: all.older)
    }
}

/// On a Mac older than the recogniser, where nothing is ever ready to hear
private final class Deaf: Listening {
    let news = AsyncStream<SayNews> { $0.finish() }
    func stop(quiet: Bool) {}
    func drop(quiet: Bool) {}
}
