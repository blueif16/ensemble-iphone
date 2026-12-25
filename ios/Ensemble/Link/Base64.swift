import CryptoKit
import Foundation

nonisolated private let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".utf8)
/// What each byte stands for as a letter, and 255 for one that is none
nonisolated private let places: [UInt8] = {
    var all = [UInt8](repeating: 255, count: 256)
    for (place, letter) in letters.enumerated() { all[Int(letter)] = UInt8(place) }
    return all
}()

// All that a computer says comes through here, also its films. So both go once over the bytes, and make no string on the way.
nonisolated extension Data {
    /// As base64url, without its end.
    var b64: String {
        let size = (count * 4 + 2) / 3
        return letters.withUnsafeBufferPointer { letters in
            withUnsafeBytes { (from: UnsafeRawBufferPointer) in
                String(unsafeUninitializedCapacity: size) { to in
                    var (at, bits, have) = (0, UInt32(0), 0)
                    for byte in from {
                        bits = bits << 8 | UInt32(byte)
                        have += 8
                        while have >= 6 {
                            have -= 6
                            to[at] = letters[Int(bits >> UInt32(have) & 63)]
                            at += 1
                        }
                    }
                    if have > 0 { to[at] = letters[Int(bits << UInt32(6 - have) & 63)] }
                    return size
                }
            }
        }
    }

    /// Nothing when it isn't base64url.
    init?(b64: String?) {
        guard var b64, b64.utf8.count % 4 != 1 else { return nil }
        var its = Data(count: b64.utf8.count * 3 / 4)
        let fits = its.withUnsafeMutableBytes { (to: UnsafeMutableRawBufferPointer) in
            b64.withUTF8 { from in
                places.withUnsafeBufferPointer { places in
                    var (at, bits, have) = (0, UInt32(0), 0)
                    for letter in from {
                        let place = places[Int(letter)]
                        if place > 63 { return false }
                        bits = bits << 6 | UInt32(place)
                        have += 6
                        if have >= 8 {
                            have -= 8
                            to[at] = UInt8(truncatingIfNeeded: bits >> UInt32(have))
                            at += 1
                        }
                    }
                    return true
                }
            }
        }
        guard fits else { return nil }
        self = its
    }

    static func random(_ count: Int) -> Data { SymmetricKey(size: .init(bitCount: count * 8)).withUnsafeBytes { Data($0) } }
}
