import Foundation

/// A language that this phone can write down when somebody speaks it
nonisolated struct Tongue: Hashable, Identifiable, Sendable {
    /// As the recogniser calls it, "zh_CN"
    let id: String
    /// Only the recogniser that also takes the keyboard's dictation has it, or is there at all on an older phone
    let isOlder: Bool

    init(_ its: Locale, isOlder: Bool) { (id, self.isOlder) = (its.identifier, isOlder) }

    /// In its own words: "English", "中文"
    var name: String { Self.first([id]) }
    /// With its country where another one of `all` has the same name: "English (United Kingdom)"
    func name(among all: [Tongue]) -> String {
        all.contains { $0 != self && $0.name == name } ? Self.said(id) { its, _ in its.localizedString(forIdentifier: id) } : name
    }
    /// The name of the first of the phone's languages
    static func first(_ phone: [String]) -> String { said(phone.first ?? "en") { $0.localizedString(forLanguageCode: $1) } }
    private static func said(_ id: String, _ how: (Locale, String) -> String?) -> String {
        let its = Locale(identifier: id), words = how(its, its.language.languageCode?.identifier ?? id) ?? id
        return words.prefix(1).uppercased(with: its) + words.dropFirst()
    }

    /// The one to write down in: what the person picked, else the first of the phone's languages that a recogniser has, the better one before the older.
    /// `phone`: the languages in the phone's settings, in the person's order
    static func pick(_ picked: String?, phone: [String], newer: [Locale], older: [Locale]) -> Tongue? {
        for wanted in [picked].compactMap({ $0 }) + phone {
            if let its = match(wanted, newer) { return Tongue(its, isOlder: false) }
            if let its = match(wanted, older) { return Tongue(its, isOlder: true) }
        }
        return nil
    }

    /// All of the phone's languages that it can be
    static func own(phone: [String], newer: [Locale], older: [Locale]) -> [Tongue] {
        phone.reduce(into: []) { own, one in if let its = pick(nil, phone: [one], newer: newer, older: older), !own.contains(its) { own.append(its) } }
    }

    /// The same language in the same writing: the one of the same country, else of the country it is mostly spoken in
    private static func match(_ wanted: String, _ all: [Locale]) -> Locale? {
        let its = full(wanted), same = all.filter { let one = full($0.identifier); return one.languageCode == its.languageCode && one.script == its.script }
        let most = full([its.languageCode?.identifier, its.script?.identifier].compactMap { $0 }.joined(separator: "-")).region
        return same.first { full($0.identifier).region == its.region } ?? same.first { full($0.identifier).region == most } ?? same.first
    }
    /// With what "zh-CN" leaves out: that it is written in simplified letters
    private static func full(_ id: String) -> Locale.Language { Locale.Language(identifier: Locale(identifier: id).language.maximalIdentifier) }
}
