import AVFoundation

/// The microphone, on a queue of its own: iOS takes some tenths of a second to turn it on and off, and the page doesn't wait for that. It is on for one at
/// a time, and only between `on` and `off`.
nonisolated final class Microphone: @unchecked Sendable {
    nonisolated enum News {
        case sound(AVAudioPCMBuffer)
        /// iOS has taken it away
        case taken
        case broke
        /// Always the last one
        case off
    }
    static let shared = Microphone()

    private let queue = DispatchQueue(label: "microphone", qos: .userInitiated)
    /// The queue's alone, as all that is in it
    private var now: Use?

    nonisolated private final class Use: @unchecked Sendable {
        let id: UUID
        let to: @Sendable (News) -> Void
        var engine: AVAudioEngine?
        var watches: [any NSObjectProtocol] = []
        /// How often its sound took another way
        var turns = 0
        init(_ id: UUID, _ to: @escaping @Sendable (News) -> Void) { (self.id, self.to) = (id, to) }
    }

    func on(_ id: UUID, _ to: @escaping @Sendable (News) -> Void) {
        queue.async { [self] in
            // The one before has let go a moment ago
            if let now { shut(now) }
            let its = Use(id, to)
            now = its
            do {
                try Sounds.hear()
                if let taken = Sounds.taken {
                    its.watches.append(NotificationCenter.default.addObserver(forName: taken, object: nil, queue: nil) { [self] note in
                        if Sounds.isTaken(note) { queue.async { self.end(its, .taken, quiet: true) } }
                    })
                }
                try open(its)
            } catch { end(its, .broke) }
        }
    }

    /// `quiet`: nothing else of the app is heard, so other apps may go on. What was said just before is still in a buffer of up to a tenth of a second: that
    /// one is waited for, unless nothing of it is wanted (`now`).
    func off(_ id: UUID, quiet: Bool, now atOnce: Bool) {
        queue.asyncAfter(deadline: .now() + (atOnce ? 0 : 0.1)) { [self] in
            guard let now, now.id == id else { return }
            shut(now)
            Sounds.rest(quiet: quiet)
        }
    }

    private func open(_ its: Use) throws {
        // A new one each time: it asks only once which form the sound has
        let engine = AVAudioEngine(), input = engine.inputNode, format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Refused(code: "failed") }
        its.engine = engine
        let to = its.to
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in to(.sound(buffer)) }
        its.watches.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [self] _ in
            queue.async { self.turn(its) }
        })
        engine.prepare()
        try engine.start()
    }

    /// Headphones were pulled out, or the phone has only just turned to its microphone: the engine stands still then, and goes on with the new way
    private func turn(_ its: Use) {
        guard now === its, its.engine?.isRunning == false else { return }
        its.engine?.inputNode.removeTap(onBus: 0)
        its.turns += 1
        do {
            guard its.turns < 6 else { throw Refused(code: "failed") }
            try open(its)
        } catch { end(its, .taken) }
    }

    /// Unless iOS has silenced the app anyway (`quiet`), a film may still be heard
    private func end(_ its: Use, _ why: News, quiet: Bool = false) {
        guard now === its else { return }
        its.to(why)
        shut(its)
        Sounds.rest(quiet: quiet)
    }

    private func shut(_ its: Use) {
        for watch in its.watches { NotificationCenter.default.removeObserver(watch) }
        its.engine?.inputNode.removeTap(onBus: 0)
        its.engine?.stop()
        (now, its.engine) = (nil, nil)
        its.to(.off)
    }
}
