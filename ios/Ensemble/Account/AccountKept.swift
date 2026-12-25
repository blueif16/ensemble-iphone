import Foundation
import Security

/// Where the session lies
protocol Safe {
    func get() -> String?
    func put(_ session: String?)
}

/// The phone's Keychain, on this device only, as for the keys of the computers (Link/Known.swift)
struct SessionInKeychain: Safe {
    private static let its: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "session", kSecAttrAccount: "person", kSecUseDataProtectionKeychain: true]

    func get() -> String? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(Self.its.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess else { return nil }
        return (found as? Data).map { String(decoding: $0, as: UTF8.self) }
    }

    func put(_ session: String?) {
        SecItemDelete(Self.its as CFDictionary)
        guard let session else { return }
        let more: [CFString: Any] = [kSecValueData: Data(session.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemAdd(Self.its.merging(more) { $1 } as CFDictionary, nil)
        if status != errSecSuccess { faults.error("the session isn't kept: \(status)") }
    }
}

/// What the account's pages show without a connection, a file for each: sealed until the phone was unlocked once after it started, and out of the backup
struct AccountFolder {
    enum Name: String { case logins, account, name, news }
    private let folder: URL

    init(_ folder: URL) {
        var folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var its = URLResourceValues()
        its.isExcludedFromBackup = true
        try? folder.setResourceValues(its)
        self.folder = folder
    }

    subscript(_ name: Name) -> JSON? {
        get { (try? Data(contentsOf: file(name))).flatMap { JSON(data: $0) } }
        nonmutating set {
            guard let newValue else { return _ = try? FileManager.default.removeItem(at: file(name)) }
            try? newValue.data.write(to: file(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
    private func file(_ name: Name) -> URL { folder.appending(path: "\(name.rawValue).json") }
}
