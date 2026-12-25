import CryptoKit
import Foundation
import ImageIO
import Security
import UserNotifications

// What the app and its notification extension (Notices/) have in common.

/// A notification as a computer writes it (crates/ensemble-host/src/tell/phones.rs, `text`). `rings`: what it is about, by the workspace's ids. A test has
/// no `data`. `answer`: what the person can say to it right there; without it a tap opens the app, and that is all.
nonisolated struct Notice: Decodable {
    struct Shows: Decodable {
        struct From: Decodable {
            let computer: String
            var rings: [String]?
        }
        let title, body, navigate: String
        var data: From?
    }
    struct Answer: Decodable {
        enum Kind: String, Decodable { case permission, question, picture, film, text, failed }
        struct Choice: Decodable { let id, words: String }
        let kind: Kind
        /// The computer's own ids. `item`: the request or the step
        let chat, item: String
        /// The draft that the notification is about. The answer names it, so none goes to another one.
        var version: String?
        var choices: [Choice]?
        /// `several`: of the choices · `own`: in words of the person's
        var several, own, approve: Bool?
        /// `whole`: the text has all of what is asked · `may`: this phone may answer
        let whole, may: Bool
        /// Of a permission: how many of the text's lines are words. After them comes the command, or the files
        var said: Int?
        var picture: Ticket?
    }
    let notification: Shows
    var app_badge: Int?
    var answer: Answer?

    private nonisolated enum Keys: CodingKey { case notification, app_badge, answer }

    init(from it: any Decoder) throws {
        let its = try it.container(keyedBy: Keys.self)
        notification = try its.decode(Shows.self, forKey: .notification)
        app_badge = try its.decodeIfPresent(Int.self, forKey: .app_badge)
        // One that this app doesn't understand takes nothing from the notification
        answer = try? its.decodeIfPresent(Answer.self, forKey: .answer)
    }

    /// The one that lies sealed in Apple's message, for whoever has these keys.
    init?(_ sealed: String?, _ keys: RingKeys?) {
        guard let body = Data(b64: sealed), let text = try? keys?.open(body), let its = try? JSONDecoder().decode(Notice.self, from: text) else { return nil }
        self = its
    }

    /// Those about one chat stand together. The address tells which one: `…#/chat/ID/step/STEP`.
    var thread: String {
        let parts = notification.navigate.split(separator: "#").last?.split(separator: "/") ?? []
        return parts.count > 1 && parts[0] == "chat" ? String(parts[1]) : ""
    }

    /// Where a tap leads on the notification that has this `userInfo`: where the computer said, whose words are opened once more for it. Whatever else stands there
    /// may be from anybody who can send through Apple.
    static func leads(_ info: [AnyHashable: Any], _ keys: RingKeys?) -> String? { Notice(info["sealed"] as? String, keys)?.notification.navigate }

    /// `waits`: how much waits on each computer. What this one says of its own is put down there; the icon shows the sum.
    func write(on shown: UNMutableNotificationContent, _ waits: WaitCounts) {
        let its = notification
        (shown.title, shown.body, shown.threadIdentifier, shown.sound) = (its.title, its.body, thread, .default)
        shown.userInfo = ["sealed": shown.userInfo["sealed"] ?? "", "rings": its.data?.rings ?? []]
        (shown.subtitle, shown.categoryIdentifier) = ("", "") // whoever sends through Apple puts no line of their own on it, and no buttons
        guard let computer = its.data?.computer, let app_badge else { return }
        waits.put([computer: app_badge])
        shown.badge = waits.all as NSNumber
    }

    /// What can be pressed on it, no more than the computer lets. `pictured`: the picture that it is about stands there. Nothing when it is about nothing that
    /// can be answered.
    func buttons(pictured: Bool) -> Buttons? {
        guard let answer, let from = notification.data else { return nil }
        guard answer.may else { return .look }
        let own = answer.own == true
        switch answer.kind {
        case .permission:
            let may = answer.choices?.map(\.id) ?? []
            // iOS may take a % and what follows out of a text (UNNotificationContent, `body`): then what is read there isn't what is asked
            if answer.whole, may.contains(Press.accept), !(notification.title + notification.body).contains("%") { return .allow }
            return may.contains(Press.decline) ? .decline : .look
        case .question:
            // Where several may be taken there has to be room to send them
            if let count = answer.choices?.count, count > 0, answer.several != true || count < Buttons.most { return own ? .choices : .choicesOnly }
            return own ? .answer : .look
        case .picture where pictured && answer.approve == true: return own ? .approve : .approveOnly
        case .picture, .film, .text: return own ? .change : .look
        // Nobody refuses it when the agent goes on already: the app looks whether this still rings
        case .failed: return from.rings?.first == nil ? .look : .fix
        }
    }

    /// Puts them there, and the picture once there is one, as a file
    func offers(on shown: UNMutableNotificationContent, _ picture: URL? = nil) {
        if let picture, let from = answer?.picture?.from {
            // iOS takes the file to where it keeps them. One that it doesn't take is left nowhere
            if let its = try? UNNotificationAttachment(identifier: from, url: picture, options: Self.square(picture)) { shown.attachments = [its] } else { try? FileManager.default.removeItem(at: picture) }
        }
        guard let buttons = self.buttons(pictured: !shown.attachments.isEmpty) else { return }
        shown.categoryIdentifier = buttons.rawValue
        opened(buttons).put(on: &shown.userInfo)
    }

    /// What is to be read on it when it is opened, and which choices it has
    func opened(_ buttons: Buttons) -> OpenedNotice {
        var opened = OpenedNotice()
        guard let answer else { return opened }
        switch answer.kind {
        case .permission: (opened.asks, opened.isCommand, opened.isCut) = (answer.said ?? 1, answer.said != nil, !answer.whole && notification.body.hasSuffix("…"))
        case .failed: opened.asks = 1
        case .film: opened.isFilm = true
        case .question where buttons == .choices || buttons == .choicesOnly: (opened.choices, opened.several) = ((answer.choices ?? []).map { [$0.id, $0.words] }, answer.several == true)
        default: break
        }
        return opened
    }

    /// While the notification lies there iOS has a small square for the picture: its middle, and not all of it squeezed in
    private static func square(_ picture: URL) -> [AnyHashable: Any]? {
        guard let source = CGImageSourceCreateWithURL(picture as CFURL, nil), let its = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = its[kCGImagePropertyPixelWidth] as? CGFloat, let height = its[kCGImagePropertyPixelHeight] as? CGFloat, width > 0, height > 0 else { return nil }
        let wide = min(1, height / width), high = min(1, width / height)
        return [UNNotificationAttachmentOptionsThumbnailClippingRectKey: CGRect(x: (1 - wide) / 2, y: (1 - high) / 2, width: wide, height: high).dictionaryRepresentation]
    }

    /// The picture it is about, as a file. Nothing when it can't be had: then the notification goes without it.
    func picture() async -> URL? {
        guard let page = URL(string: notification.navigate), let picture = try? await answer?.picture?.picture(at: page), let ending = Ticket.ending(picture) else { return nil }
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).\(ending)")
        do { try picture.write(to: file) } catch { return nil }
        return file
    }
}

/// One of the app's own, about what the person has answered on a computer's
nonisolated struct OwnNotice: Hashable, Sendable {
    /// Of what is in the outbox, or of the notification that was answered
    var id: String
    var title, words: String
    /// The computer's: a tap leads where that one did, and the two stand together
    var sealed: String?
    /// The answer hasn't gone yet, and can be taken back there
    var isKept = false
}

/// How the computers seal for this phone alone, as a browser would have it (RFC 8291): a pair of keys and a secret. Only the computers get the public half
/// and the secret.
nonisolated struct RingKeys: Codable {
    private let own: Data
    let auth: Data

    init() { (own, auth) = (P256.KeyAgreement.PrivateKey().rawRepresentation, .random(16)) }
    init(own: Data, auth: Data) { (self.own, self.auth) = (own, auth) }

    private var key: P256.KeyAgreement.PrivateKey { get throws { try .init(rawRepresentation: own) } }
    /// `p256dh`
    var publicKey: Data { get throws { try key.publicKey.x963Representation } }

    /// What is in a message (`aes128gcm`, RFC 8188, of one record): its salt, the size of a record, the key it was made with, and what is sealed.
    func open(_ body: Data) throws -> Data {
        let body = [UInt8](body)
        guard body.count > 86, body[20] == 65 else { throw CryptoKitError.incorrectParameterSize }
        let (salt, theirs, sealed) = (body[..<16], body[21..<86], body[86...])
        let shared = try key.sharedSecretFromKeyAgreement(with: .init(x963Representation: theirs))
        let secret = try shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: auth, sharedInfo: Data("WebPush: info\0".utf8) + publicKey + theirs, outputByteCount: 32)
        nonisolated func part(_ name: String, _ count: Int) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: secret, salt: salt, info: Data("Content-Encoding: \(name)\0".utf8), outputByteCount: count)
        }
        let nonce = part("nonce", 12).withUnsafeBytes { Data($0) }
        let plain = try AES.GCM.open(.init(nonce: .init(data: nonce), ciphertext: sealed.dropLast(16), tag: sealed.suffix(16)), using: part("aes128gcm", 16))
        // The end's mark, and nothing but zeros after it
        guard let end = plain.lastIndex(where: { $0 != 0 }), plain[end] == 2 else { throw CryptoKitError.incorrectParameterSize }
        return plain[..<end]
    }

    // --- where they lie: in the one group of the Keychain that the extension reads too, and nothing else is in it (Link/Known.swift) ---

    /// `KeysGroup` in the Info.plist of both. A trial on a Mac has none
    private static var place: [CFString: Any] {
        var its: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "notifications", kSecAttrAccount: "keys", kSecUseDataProtectionKeychain: true]
        its[kSecAttrAccessGroup] = Bundle.main.object(forInfoDictionaryKey: "KeysGroup")
        return its
    }

    static var kept: RingKeys? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(place.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(RingKeys.self, from: data)
    }

    /// Nothing takes them away.
    static func keep(_ keys: RingKeys?) {
        SecItemDelete(place as CFDictionary)
        guard let keys, let data = try? JSONEncoder().encode(keys) else { return }
        SecItemAdd(place.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil)
    }
}

/// How much waits for the person, by computer: each message says it of the one it is from, and the app of all that it knows. In the folder that the app
/// and its extension share, a number for each, since both may write at once.
nonisolated struct WaitCounts {
    /// `GroupFolder` in the Info.plist of both: the app's group, `group.` and its bundle id
    static var shared: WaitCounts { WaitCounts(UserDefaults(suiteName: Bundle.main.object(forInfoDictionaryKey: "GroupFolder") as? String) ?? .standard) }

    private let its: UserDefaults
    init(_ its: UserDefaults) { self.its = its }

    private var numbers: [String: Int] { its.dictionaryRepresentation().filter { $0.key.hasPrefix("waits:") }.compactMapValues { $0 as? Int } }

    /// `of`: the computers there are; what the others said goes.
    func put(_ now: [String: Int], of all: [String]? = nil) {
        for (id, count) in now { its.set(count, forKey: "waits:\(id)") }
        if let all { for key in numbers.keys where !all.contains(String(key.dropFirst(6))) { its.removeObject(forKey: key) } }
    }

    var all: Int { numbers.values.reduce(0, +) }
}
