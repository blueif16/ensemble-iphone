import AVFoundation
import SwiftUI

/// A film of the computers', played out of its pieces (FilmLoader.swift). `path` may name a second to begin at (`film.mp4#t=4.5`), and a name may have
/// a # too. Nothing but its length is asked for before it is played or a place in it is looked at.
@Observable
final class FilmPlayer {
    let chat, path: String
    /// The second it begins at
    let from: Double

    /// How long it is, as far as that is known
    private(set) var total: Double
    /// Where it is. It changes while the film runs and while the person looks for a place.
    private(set) var time: Double
    /// The same as the person reads it, so that the words change ten times a second and not with each picture
    private(set) var clock: String
    private(set) var size: CGSize?
    /// Which file it is that is shown: its SHA-256
    private(set) var version: String?
    private(set) var plays = false
    /// The player has the film, so there is something of its own to draw
    private(set) var isOpen = false
    /// It wants to go on, and what comes next isn't there yet
    private(set) var waits = false
    /// Its own picture stands there, not the still one
    private(set) var began = false
    private(set) var isSeeking = false
    private(set) var muted = false
    private var broken: String?
    private var isAway = false
    private(set) var held = false

    @ObservationIgnored let player: AVPlayer = {
        let its = AVPlayer()
        its.allowsExternalPlayback = false // nobody else can read the pieces
        its.actionAtItemEnd = .pause
        return its
    }()
    @ObservationIgnored var onstart: (() -> Void)?

    @ObservationIgnored private let phone: Phone
    private var film: Film?
    @ObservationIgnored private var loader: FilmLoader?
    @ObservationIgnored private var opening: Task<Film, any Error>?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []
    @ObservationIgnored private var ticks: Any?
    /// Where to go when the last search is over: one at a time, always the newest
    @ObservationIgnored private var next: Double?
    @ObservationIgnored private var ready = false
    /// The last thing that was asked of it is to play
    @ObservationIgnored private var goes = false
    /// One film is heard at a time
    private(set) static weak var heard: FilmPlayer?

    init(_ phone: Phone, chat: String, path whole: String, seconds: Double? = nil) {
        let (path, from) = Self.parts(whole)
        (self.phone, self.chat, self.path, self.from) = (phone, chat, path, from)
        (total, time, clock) = (seconds ?? 0, from, W.clock(from))
    }

    /// The film's name, and the second behind its last #
    nonisolated static func parts(_ whole: String) -> (path: String, from: Double) {
        guard let cut = whole.lastIndex(of: "#"), whole[cut...].contains("=") else { return (whole, 0) }
        let t = whole[whole.index(after: cut)...].split(separator: "&").first { $0.hasPrefix("t=") }?.dropFirst(2)
        return (String(whole[..<cut]), t.flatMap { Double($0.prefix { $0.isNumber || $0 == "." }) } ?? 0)
    }

    // ---------- what stands under it, and over it when something is wrong ----------

    /// Why it can't be seen, or how much of what the player waits for is up; nothing when all is well
    var says: String? {
        if let broken { return broken }
        if isAway { return phone.files.away(chat) }
        guard let film, film.isOlder ? !began : isSeeking || waits else { return nil }
        let its = phone.whose(chat)
        if film.isCopy { return film.share.map { its.live ? W.onItsWay(its.name, $0) : W.partlyHere(its.name, $0) } }
        return its.off ? phone.files.onlyOn(chat) : nil
    }

    // ---------- opening ----------

    /// Asks how long and how large it is. With its computer off it waits for it, or for its copy, and opens then by itself.
    func open() async {
        do { _ = try await load() } catch { wait(error) }
    }

    private func load() async throws -> Film {
        if let film { return film }
        let task = opening ?? Task { try await phone.files.film(chat, path) }
        opening = task
        do {
            let its = try await task.value
            if film == nil, opening == task { take(its) }
            opening = nil
            return film ?? its
        } catch {
            if opening == task { opening = nil }
            throw error
        }
    }

    private func take(_ its: Film) {
        (film, version) = (its, its.version)
        if let s = its.seconds, s > 0 { total = s }
        if let w = its.width, let h = its.height, w > 0, h > 0 { size = CGSize(width: w, height: h) }
        (broken, isAway) = (nil, false)
    }

    private func wait(_ error: any Error) {
        guard let code = (error as? Refused)?.code, code == "away" || code == "lost", waiting == nil else { return }
        isAway = true
        waiting = Task { [weak self, files = phone.files, chat, path] in
            await files.whenThere(chat, path)
            guard !Task.isCancelled, let self else { return }
            waiting = nil
            await open()
        }
    }

    /// Gives the film to the player, which asks for the bytes then
    private func begin(_ film: Film) {
        guard loader == nil else { return }
        let loader = FilmLoader(bytes: film.length, kind: film.kind) { [weak self] from, to in
            do { return try await film.bytes(from: from, to: to) } catch {
                if await film.failed != nil { await self?.fail() }
                throw error
            }
        }
        (self.loader, isOpen) = (loader, true)
        let item = AVPlayerItem(asset: loader.asset())
        watching = [
            item.observe(\.status) { [weak self] item, _ in let status = item.status; Task { @MainActor in self?.turned(status, item) } },
            player.observe(\.timeControlStatus) { [weak self] _, _ in Task { @MainActor in self?.turned() } },
        ]
        ticks = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] at in
            MainActor.assumeIsolated { self?.ticked(at.seconds) }
        }
        player.isMuted = muted
        player.replaceCurrentItem(with: item)
        if next == nil, time > 0 { next = time }
    }

    private func turned(_ status: AVPlayerItem.Status, _ item: AVPlayerItem) {
        guard player.currentItem === item else { return }
        switch status {
        case .readyToPlay:
            ready = true
            if item.duration.seconds.isFinite, item.duration.seconds > 0 { total = item.duration.seconds }
            if item.presentationSize.width > 0 { size = item.presentationSize }
            if let to = next { go(to) }
        case .failed: fail()
        default: break
        }
    }

    private func turned() {
        switch player.timeControlStatus {
        case .playing:
            (waits, plays, began) = (false, true, true)
            if Self.heard !== self { Self.heard?.pause() }
            Self.heard = self
            onstart?()
        case .waitingToPlayAtSpecifiedRate: waits = true
        case .paused: (plays, waits) = (false, false)
        @unknown default: break
        }
    }

    private func ticked(_ at: Double) { if !held, !isSeeking, plays { put(at) } }

    private func put(_ at: Double) {
        guard at.isFinite else { return }
        time = min(max(0, at), total > 0 ? total : at)
        let words = W.clock(time)
        if clock != words { clock = words }
    }

    // ---------- what the person does ----------

    func toggle() { if plays || waits { pause() } else { Task { await play() } } }

    func play() async {
        (goes, waits) = (true, true)
        do {
            let its = try await load()
            guard goes else { return } // paused, or at another place, or gone from the page while it was opened
            begin(its)
        } catch {
            waits = false
            broken = phone.files.whyNot(error, chat, offline: W.filmNeedsConnection, or: W.cantPlay)
            return wait(error)
        }
        if total > 0, time > total - 0.04 { look(at: 0) } // it has ended: `look` goes no further than that
        aloud()
        player.play()
    }

    func pause() {
        goes = false
        player.pause()
        if !plays { waits = false }
    }
    func mute() { muted.toggle(); player.isMuted = muted }

    /// Stops and shows this second
    func seek(_ to: Double) {
        pause()
        look(at: to)
    }

    /// The second that stands under the film, for a note on it
    var second: Double { (time * 10 + 1e-6).rounded(.down) / 10 }

    /// While a finger is on the line
    func hold(_ on: Bool) { held = on }

    func look(at to: Double) {
        let to = max(0, min(total > 0 ? total - 0.04 : to, to))
        put(to)
        next = to
        if ready { if !isSeeking { go(to) } } else if loader == nil {
            Task { do { begin(try await load()) } catch { wait(error) } }
        }
    }

    private func go(_ to: Double) {
        next = nil
        isSeeking = true
        player.seek(to: CMTime(seconds: to, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] done in
            Task { @MainActor in self?.arrived(done) }
        }
    }
    private func arrived(_ done: Bool) {
        isSeeking = false
        if done { began = true }
        if let to = next { go(to) }
    }

    // ---------- the end ----------

    /// It can't go on. Its pieces may have gone from the cloud: on with the version after it or from the computer, or it says where the film is
    private func fail() {
        guard let film else { return }
        let ran = plays || waits, why = film.failed
        rest()
        if film.isCopy, why?.code == "gone" {
            Task { if ran { await play() } else { do { _ = try await load() } catch { broken = phone.files.whyNot(error, chat, offline: W.filmNeedsConnection, or: W.cantPlay) } } }
        } else {
            broken = why.map { phone.files.whyNot($0, chat, offline: { _ in W.cantPlay }, or: W.cantPlay) } ?? W.cantPlay
        }
    }

    /// Gives back all that it holds and stays at its second: it isn't seen any more
    func rest() {
        player.pause()
        if let ticks { player.removeTimeObserver(ticks) }
        ticks = nil
        watching = []
        player.replaceCurrentItem(with: nil)
        loader?.end()
        film?.close()
        waiting?.cancel()
        (loader, film, waiting, opening, next) = (nil, nil, nil, nil, nil)
        (ready, goes, isOpen, isSeeking, plays, waits, began, held, isAway) = (false, false, false, false, false, false, false, false, false)
    }
}
