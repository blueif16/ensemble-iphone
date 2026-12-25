import AVFoundation

/// A film's sound makes room for the person's voice and comes back exactly as it was
final class Fade {
    fileprivate let player: AVPlayer
    private var goes: Task<Void, Never>?
    init(_ player: AVPlayer) { self.player = player }

    func lower(_ on: Bool) {
        goes?.cancel()
        let from = player.volume, to: Float = on ? 0.12 : 1
        goes = Task { [player] in
            for k in 1...6 {
                try? await Task.sleep(for: .milliseconds(40))
                if Task.isCancelled { return }
                player.volume = k == 6 ? to : from + (to - from) * Float(k) / 6
            }
        }
    }
}

extension Saying {
    /// This film goes on while they speak, whether it runs when they begin or later
    func keepsRunning(_ film: FilmPlayer) {
        let sound = Fade(film.player)
        lower = { sound.lower($0) }
        pause = { [weak film] in film?.pause() }
        plays = { [weak film] in film?.plays ?? false }
    }

    /// Whichever film is heard when they begin
    func keepsRunningAny() {
        var sound: Fade?
        lower = { on in
            if on, let player = FilmPlayer.heard?.player, sound?.player !== player { sound = Fade(player) }
            sound?.lower(on)
        }
        pause = { FilmPlayer.heard?.pause() }
        plays = { FilmPlayer.heard?.plays ?? false }
    }
}
