import AVFoundation
import CoreMedia
import Speech

/// iOS's own two that write down what is said, both on the phone alone: the newer one, which hears better and is only on newer phones and for some
/// languages, and the one of the keyboard's dictation.
@available(iOS 26, macOS 26, *)
nonisolated enum Recogniser: Sendable {
    case newer(SpeechTranscriber), older(DictationTranscriber)

    init(_ tongue: Tongue) {
        let its = Locale(identifier: tongue.id)
        self = tongue.isOlder
            ? .older(DictationTranscriber(locale: its, contentHints: [.shortForm], transcriptionOptions: [.punctuation], reportingOptions: [.volatileResults], attributeOptions: []))
            : .newer(SpeechTranscriber(locale: its, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: []))
    }

    /// The languages of each. The newer one has none on a phone that can't run it
    static func languages() async -> (newer: [Locale], older: [Locale]) { (await SpeechTranscriber.supportedLocales, await DictationTranscriber.supportedLocales) }

    var module: any SpeechModule {
        switch self {
        case .newer(let its): its
        case .older(let its): its
        }
    }

    /// What it writes, until it has written the last of it
    func reads(_ to: @Sendable (Spoken.Part) -> Void) async throws {
        switch self {
        case .newer(let its): for try await one in its.results { to(Self.part(one, one.text)) }
        case .older(let its): for try await one in its.results { to(Self.part(one, one.text)) }
        }
    }
    private static func part(_ its: some SpeechModuleResult, _ words: AttributedString) -> Spoken.Part {
        Spoken.Part(from: its.range.start.seconds, to: its.range.end.seconds, words: String(words.characters), sure: its.isFinal)
    }
}

/// One time that the person speaks: what the microphone hears goes through the recogniser and comes out as words. The sound itself is kept nowhere.
@available(iOS 26, macOS 26, *)
final class Listens: Listening {
    let news: AsyncStream<SayNews>
    /// Until the recogniser is free for the next one. False: it broke off
    let done: Task<Bool, Never>
    private let to: AsyncStream<SayNews>.Continuation
    private let id = UUID()

    init(_ tongue: Tongue, after before: Task<Bool, Never>?, loud: @escaping @Sendable (Double) -> Void) {
        let (news, to) = AsyncStream.makeStream(of: SayNews.self)
        let (sounds, sound) = AsyncStream.makeStream(of: Sound.self)
        (self.news, self.to) = (news, to)
        // The microphone is on at once, also while the recogniser is still getting ready: what is said meanwhile waits here
        Microphone.shared.on(id) { its in
            switch its {
            case .sound(let buffer):
                sound.yield(Sound(buffer: buffer))
                loud(Sound.loud(buffer))
            case .taken: to.yield(.taken)
            case .broke: to.yield(.broke)
            case .off:
                sound.finish()
                loud(0)
            }
        }
        done = Task { await Self.reads(tongue, before, sounds, to) }
    }

    func stop(quiet: Bool) { Microphone.shared.off(id, quiet: quiet, now: false) }
    func drop(quiet: Bool) {
        to.finish()
        done.cancel()
        Microphone.shared.off(id, quiet: quiet, now: true)
    }

    @concurrent private nonisolated static func reads(_ tongue: Tongue, _ before: Task<Bool, Never>?, _ sounds: AsyncStream<Sound>, _ to: AsyncStream<SayNews>.Continuation) async -> Bool {
        // One after the other: iOS lets only few work at once
        _ = await before?.value
        let its = Recogniser(tongue)
        let analyzer = SpeechAnalyzer(modules: [its.module], options: SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .lingering))
        let words = Task {
            do { try await its.reads { to.yield(.words($0)) } } catch is CancellationError {} catch {
                to.yield(.broke)
                to.finish()
                return false
            }
            return true
        }
        do {
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [its.module]) else { throw Refused(code: "gone") }
            let (inputs, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
            try await analyzer.start(inputSequence: inputs)
            var turned = Turned(format), isEmpty = true
            for await one in sounds {
                guard let buffer = turned.take(one.buffer) else { continue }
                input.yield(AnalyzerInput(buffer: buffer))
                isEmpty = false
            }
            input.finish()
            try Task.checkCancellation()
            if isEmpty { await analyzer.cancelAndFinishNow() } else {
                try await withTaskCancellationHandler { try await analyzer.finalizeAndFinishThroughEndOfInput() } onCancel: { Task { await analyzer.cancelAndFinishNow() } }
            }
        } catch {
            if !Task.isCancelled { to.yield(.broke) }
            to.finish()
            await analyzer.cancelAndFinishNow()
            _ = await words.value
            return Task.isCancelled
        }
        let isWhole = await words.value
        to.finish()
        return isWhole
    }
}

/// A tenth of a second of what the microphone heard, on its way to the recogniser and to nobody else
nonisolated private struct Sound: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer

    /// From 0, a quiet room, to 1, somebody who speaks close by
    static func loud(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let its = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var all: Float = 0
        for i in 0..<Int(buffer.frameLength) { all += its[i] * its[i] }
        return min(1, max(0, (10 * log10(Double(all) / Double(buffer.frameLength) + 1e-9) + 50) / 35))
    }
}

/// The microphone's sound in the form that the recogniser takes
nonisolated private struct Turned {
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?
    init(_ format: AVAudioFormat) { self.format = format }

    mutating func take(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none // else it would hold some of the beginning back
        }
        let room = AVAudioFrameCount((Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up))
        guard let converter, room > 0, let turned = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return nil }
        nonisolated(unsafe) var left: AVAudioPCMBuffer? = buffer
        let how = converter.convert(to: turned, error: nil) { _, status in
            let now = left
            left = nil
            status.pointee = now == nil ? .noDataNow : .haveData
            return now
        }
        return how == .error || turned.frameLength == 0 ? nil : turned
    }
}
