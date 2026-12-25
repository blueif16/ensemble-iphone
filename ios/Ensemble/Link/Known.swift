import CryptoKit
import Foundation
import Security

/// What this phone keeps of a workspace it has joined. `key`: the private half of the key that it signs in with; `sealing`: that of the one that letters and
/// conversations are sealed to; `account`: the public half of the key by which a list of the devices counts; `list`: the newest of those.
nonisolated struct Known: Codable, Sendable {
    let id: String
    let service: URL
    var used: Date
    let key: Data
    let account: Data
    let sealing: Data
    var list: String

    var signs: Curve25519.Signing.PrivateKey {
        get throws { try Curve25519.Signing.PrivateKey(rawRepresentation: key) }
    }
}

/// Where that lies.
protocol Shelf {
    func all() -> [Known]
    func get(_ id: String) -> Known?
    func put(_ known: Known)
    func remove(_ id: String)
}

/// The phone's Keychain: on this device only, readable once it was unlocked after a start. An item that names no group lies in the first one of the app's
/// entitlements, which is the app's own: none of its extensions reads it. The keys of the notifications name the other one (Notify/Notice.swift).
struct Keychain: Shelf {
    private static func query(_ more: [CFString: Any] = [:]) -> CFDictionary {
        ([kSecClass: kSecClassGenericPassword, kSecAttrService: "workspace", kSecUseDataProtectionKeychain: true] as [CFString: Any]).merging(more) { $1 } as CFDictionary
    }
    private static func read(_ data: Data) -> Known? { try? JSONDecoder().decode(Known.self, from: data) }

    func all() -> [Known] {
        var found: CFTypeRef?
        guard SecItemCopyMatching(Self.query([kSecMatchLimit: kSecMatchLimitAll, kSecReturnData: true]), &found) == errSecSuccess else { return [] }
        return (found as? [Data] ?? []).compactMap(Self.read)
    }

    func get(_ id: String) -> Known? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(Self.query([kSecAttrAccount: id, kSecReturnData: true]), &found) == errSecSuccess else { return nil }
        return (found as? Data).flatMap(Self.read)
    }

    func put(_ known: Known) {
        guard let data = try? JSONEncoder().encode(known) else { return }
        let its = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly] as [CFString: Any]
        if SecItemUpdate(Self.query([kSecAttrAccount: known.id]), its as CFDictionary) == errSecItemNotFound {
            SecItemAdd(Self.query(its.merging([kSecAttrAccount: known.id]) { $1 }), nil)
        }
    }

    func remove(_ id: String) { SecItemDelete(Self.query([kSecAttrAccount: id])) }
}
