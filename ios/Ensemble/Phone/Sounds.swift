import AVFoundation
import Speech
import Synchronization

// What the phone does with its sound: a film is heard, or the microphone is on and a film goes on under it. And what only an iPhone has for that.

#if os(iOS)
nonisolated enum Sounds {
    /// Whether the microphone is on. A film that begins then must not take the sound's way from it
    private static let hears = Mutex(false)

    /// For a film (`aloud`)
    static func play() {
        hears.withLock { on in
            if on { return }
            film()
            try? AVAudioSession.sharedInstance().setActive(true)
        }
    }
    private static func film() { try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback) }

    /// For the microphone, with what is heard going on where it is heard: out of the phone or in the headphones
    static func hear() throws {
        try hears.withLock { on in
            on = true
            let its = AVAudioSession.sharedInstance()
            // By itself iOS would turn from the speaker to the small one at the ear
            let aloud = its.currentRoute.outputs.contains { $0.portType == .builtInSpeaker }
            try its.setCategory(.playAndRecord, mode: .default, options: aloud ? [.defaultToSpeaker] : [.allowBluetoothA2DP])
            // The finger feels that it slips off
            try? its.setAllowHapticsAndSystemSoundsDuringRecording(true)
            // Newer iPhones take the film's own sound out of what they hear
            if its.isEchoCancelledInputAvailable { try? its.setPrefersEchoCancelledInput(true) }
            try its.setActive(true)
        }
    }

    /// The microphone is off. `quiet`: nothing of the app is heard, so another app's music goes on
    static func rest(quiet: Bool) {
        hears.withLock { on in
            on = false
            film()
            if quiet { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }

    /// What iOS says when it takes the sound away: a call, another app that records
    static let taken: Notification.Name? = AVAudioSession.interruptionNotification
    static func isTaken(_ note: Notification) -> Bool {
        (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue
    }
}

/// iOS keeps a language for an app that has asked for it, and only a few: the one that is spoken now takes the place of the others when there is no more room
func holds(_ language: Locale) async {
    let all = await AssetInventory.reservedLocales
    if all.count >= AssetInventory.maximumReservedLocales { for one in all where one.identifier != language.identifier { await AssetInventory.release(reservedLocale: one) } }
    _ = try? await AssetInventory.reserve(locale: language)
}
#else
nonisolated enum Sounds {
    static func hear() throws {}
    static func rest(quiet: Bool) {}
    static let taken: Notification.Name? = nil
    static func isTaken(_ note: Notification) -> Bool { false }
}
func holds(_ language: Locale) async {}
#endif
