import Foundation
import Noise

/// One line of the page's own encryption (ios/Noise), and the memory it shares with the app.
nonisolated final class NoiseLine {
    private let line = noise_line()!

    deinit { noise_end(line) }

    /// Puts `given` into the line's memory, calls, and copies the result out; nothing when it didn't work. The memory may move when it grows.
    func call(_ f: (UnsafeMutableRawPointer, Int) -> Int32, _ given: Data, more: Int = 0) -> Data? {
        given.copyBytes(to: noise_room(line, given.count + more), count: given.count)
        let n = Int(f(line, given.count))
        return n < 0 ? nil : Data(bytes: noise_room(line, max(n, given.count + more)), count: n)
    }

    /// The public half of a sealing key.
    static func publicKey(of own: Data) -> Data? { NoiseLine().call({ line, _ in noise_public(line) }, own) }

    /// The key in a letter to the device with the sealing key `own`.
    static func letter(_ letter: Data, to own: Data, label: String) -> Data? { NoiseLine().call(noise_letter, own + letter + Data(label.utf8)) }

    /// The squares of the code that a camera reads: one byte for each, row by row, 1 for a dark one.
    static func squares(_ words: String) -> Data? { NoiseLine().call(noise_squares, Data(words.utf8)) }
}
