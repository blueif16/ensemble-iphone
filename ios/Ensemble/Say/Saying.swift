import Foundation

/// What hears the person: the microphone with the recogniser (Hearing.swift), or in a trial one that is pretended.
protocol Hears: AnyObject {
    /// False on a phone that has nothing to hear with: then there is no button
    var can: Bool { get }
    /// It can hear at once
    var ready: Bool { get }
    /// iOS is going to ask for the microphone, over everything
    var asks: Bool { get }
    /// Does what is missing before it can hear, and says what came of it
    func prepare() async -> Prepared
    /// The microphone goes on. Whatever goes wrong with it comes as news
    func begin() -> any Listening
}

nonisolated enum Prepared: Equatable, Sendable {
    case ready
    /// The person said no to the microphone, now or before
    case refused
    /// A language has to be fetched, and there is no connection, or it didn't work. Its name
    case away(String), failed(String)
    /// None of the languages they have on this phone is one that it can write down. The first of them
    case strange(String)
    /// This phone can't do it
    case never
}

/// One time that the person speaks
protocol Listening: AnyObject {
    /// It ends after the last words
    var news: AsyncStream<SayNews> { get }
    /// The microphone goes off; words that are on their way still come. `quiet`: nothing else of the app is to be heard, so other apps may go on
    func stop(quiet: Bool)
    /// Off as well, and nothing more comes
    func drop(quiet: Bool)
}
nonisolated enum SayNews: Equatable, Sendable {
    case words(Spoken.Part)
    /// iOS took the microphone away: a call, another app
    case taken
    case broke
}

/// Where the words of one time go
struct SaysTo {
    /// The note's, where it becomes one
    var id: String?
    /// Where that is, as the person reads it: "0:06.9", "Picture 2"; and as VoiceOver says it afterwards: "Note at 0:06.9"
    var at, called: String?
    /// The film's second there
    var second: Double?
    /// With each word, while they speak
    var grows: (String) -> Void = { _ in }
    /// They have let go; and again with each word that still comes
    var stands: (String) -> Void
    /// Nothing was said, or they took it back
    var falls: () -> Void = {}
}

/// A place where the person can speak instead of typing: a draft's page (SaysNote.swift), a message box (SaysText.swift). It has the order of things: they
/// hold the button and talk, and let go; they slide off, and nothing stays; a short press doesn't end it, the next one does. What they said in one go is a
/// `Hold` until its last words are in, also when they are speaking again already.
@Observable
final class Saying {
    @Observable
    final class Hold {
        fileprivate(set) var spoken = Spoken()
        let goes: SaysTo
        fileprivate let its: any Listening
        @ObservationIgnored fileprivate var reads: Task<Void, Never>?
        @ObservationIgnored fileprivate var limit: Task<Void, Never>?
        @ObservationIgnored fileprivate var stood = ""
        @ObservationIgnored fileprivate var isDropped = false
        @ObservationIgnored fileprivate var isBroken = false
        fileprivate init(_ its: any Listening, _ goes: SaysTo) { (self.its, self.goes) = (its, goes) }
    }

    /// What stands over the button for a moment
    enum Tip: Equatable {
        case slide, letGo, again
        /// It can hear from now on: hold it
        case hold
        case nothing
        /// It broke off; `some`: something was heard before that
        case broke(some: Bool)
        case away(String), failed(String), strange(String)
    }
    /// What came of one time, once its last words are in
    struct Came: Equatable {
        fileprivate let id = UUID()
        /// Where it stands, and the words; none where nothing was heard
        let called: String?, words: String?
        /// They took it back
        let isGone: Bool
    }

    /// They are speaking
    private(set) var now: Hold?
    /// The finger is off the button: let go there and nothing stays
    private(set) var slips = false
    /// It goes on without the finger, until the next press
    private(set) var stays = false
    /// The person has said no to the microphone, for which there is a sheet
    var isRefused = false
    var tip: Tip? { now == nil ? said : slips ? .letGo : stays ? .again : .slide }
    private var said: Tip?
    /// Counts what stands after somebody let go, for the touch that answers it
    private(set) var stood = 0
    /// The note that stood there last
    private(set) var landed: String?
    /// The last one, unless they speak again already: then nothing is said into the microphone
    private(set) var came: Came?

    /// Where the words go that begin now; nothing where none may be said
    @ObservationIgnored var goes: () -> SaysTo? = { nil }
    /// A film that runs meanwhile: its sound makes room and comes back, and it stands still while iOS asks for something
    @ObservationIgnored var lower: (Bool) -> Void = { _ in }
    @ObservationIgnored var pause: () -> Void = {}
    @ObservationIgnored var plays: () -> Bool = { false }

    var can: Bool { hears.can }

    private let hears: any Hears
    private let clock: () -> Double
    private let least, most: Double
    private var ending: [Hold] = []
    private var after: Task<Void, Never>?
    @ObservationIgnored private var finger = false
    /// The finger is on it to end what goes on without it
    @ObservationIgnored private var ends = false
    @ObservationIgnored private var began = 0.0
    private var preparing: Task<Void, Never>?
    @ObservationIgnored private var fades: Task<Void, Never>?

    /// `least`: a press shorter than that doesn't end it. `most`: so long it waits for the last words, in seconds
    init(_ hears: any Hears = Hearing.shared, least: Double = 0.3, most: Double = 10, clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime }) {
        (self.hears, self.least, self.most, self.clock) = (hears, least, most, clock)
    }

    // ---------- the button ----------

    func down() {
        guard !finger else { return }
        (finger, ends) = (true, now != nil)
        if !ends { begin() }
    }
    func moved(off: Bool) { if finger, !ends, now != nil, !stays, slips != off { slips = off } }
    /// Also when iOS takes the finger's movement away
    func up() {
        guard finger else { return }
        finger = false
        guard now != nil else { return }
        if ends { end() } else if slips { drop() } else if clock() - began < least { stays = true } else { end() }
    }
    /// Pressed without a finger that could hold it: VoiceOver, a switch
    func press() {
        if now != nil { return end() }
        begin()
        stays = now != nil
    }

    // ---------- one time ----------

    private func begin() {
        tell(nil)
        guard hears.ready else { return prepare() }
        guard let goes = goes() else { return }
        lower(true)
        let its = Hold(hears.begin(), goes)
        (now, slips, stays, began) = (its, false, false, clock())
        its.reads = Task {
            for await news in its.its.news { takes(news, its) }
            over(its)
        }
    }

    /// What was said stands. It ends so as well when the page goes, the app is put away or iOS takes the microphone.
    func end() {
        guard let its = close() else { return }
        its.its.stop(quiet: !plays())
        lower(false)
        ending.append(its)
        stand(its)
        its.limit = Task {
            try? await Task.sleep(for: .seconds(most))
            if !Task.isCancelled { its.its.drop(quiet: !plays()) }
        }
    }

    /// Nothing of it stays
    func drop() {
        guard let its = close() else { return }
        its.isDropped = true
        its.its.drop(quiet: !plays())
        lower(false)
        its.goes.falls()
        came = Came(called: its.goes.called, words: nil, isGone: true)
    }

    private func close() -> Hold? {
        guard let its = now else { return nil }
        (now, slips, stays) = (nil, false, false)
        return its
    }

    /// Does this once the last words are in, and at once when they are: what is sent has all that was said
    func then(_ act: @escaping () -> Void) {
        guard !ending.isEmpty else { return act() }
        guard after == nil else { return }
        after = Task {
            while let one = ending.first { await one.reads?.value }
            after = nil
            act()
        }
    }
    /// Something was pressed, and is done with the last words
    var holdsBack: Bool { after != nil }

    private func takes(_ news: SayNews, _ its: Hold) {
        guard !its.isDropped else { return }
        switch news {
        case .words(let part):
            its.spoken.takes(part)
            if its === now { its.goes.grows(its.spoken.words) } else { stand(its) }
        case .broke: its.isBroken = true
        case .taken: if its === now { end() }
        }
    }

    private func over(_ its: Hold) {
        // It broke off while they were speaking
        if its === now { end() }
        its.limit?.cancel()
        ending.removeAll { $0 === its }
        if its.isDropped { return }
        let isEmpty = its.spoken.words.isEmpty
        if isEmpty { its.goes.falls() } else { stand(its) }
        guard now == nil else { return }
        if isEmpty || its.isBroken { tell(its.isBroken ? .broke(some: !isEmpty) : .nothing) }
        came = Came(called: its.goes.called, words: isEmpty ? nil : its.spoken.words, isGone: false)
    }

    private func stand(_ its: Hold) {
        let words = its.spoken.words
        guard !words.isEmpty, words != its.stood else { return }
        if its.stood.isEmpty { (stood, landed) = (stood + 1, its.goes.id) }
        its.stood = words
        its.goes.stands(words)
    }

    // ---------- before it can hear ----------

    /// The first time iOS asks for the microphone, and a language may have to be fetched. The finger is long gone when that is done, so they hold it again.
    func prepare() {
        guard preparing == nil else { return }
        let asks = hears.asks
        if asks { pause() }
        preparing = Task {
            let how = await hears.prepare()
            preparing = nil
            switch how {
            case .ready: tell(.hold)
            case .refused:
                // They have only just said no: that is an answer, and what to do about it is said when they press again
                if asks { break }
                pause()
                isRefused = true
            case .strange(let name): tell(.strange(name))
            case .away(let name): tell(.away(name))
            case .failed(let name): tell(.failed(name))
            case .never: break // the button goes
            }
        }
    }

    private func tell(_ tip: Tip?) {
        fades?.cancel()
        said = tip
        guard tip != nil else { return }
        fades = Task {
            try? await Task.sleep(for: .seconds(3.6))
            if !Task.isCancelled { said = nil }
        }
    }
}
