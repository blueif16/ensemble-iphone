import Foundation

/// Every word of the account's pages. Where the website's page (cloud/account/page.js, "words" and what follows) or the page for signing in
/// (cloud/src/sign-in.ts) has a sentence for the same thing, it is that one.
nonisolated enum A {
    // ---------- signing in ----------

    static let meet = "Meet \(PRODUCT), a studio for you and your agents"
    static let what = "See what the agents on your computer are making, and answer them when they need you."
    static func with(_ login: Login) -> String { "Continue with \(login.name)" }
    static let without = "Connect without an account"
    static let policy = "Privacy policy"
    static let signIn = "Sign in"
    static let signInFor = "Then you see your devices here, and what our cloud has from them."
    /// What the service gets from whoever signs in. Apple has no picture to give.
    static func weGet(_ logins: [Login]) -> String {
        let pictures = logins.filter { $0 != .apple }
        let from = logins.map(\.name)
        let never = "We never see your password."
        if pictures.isEmpty { return "We get your name and your address from Apple. \(never)" }
        if pictures == logins { return "We get your name, your picture and your address from \(list(from, "or")). \(never)" }
        return "We get your name and your address from \(list(from, "or")), and your picture from \(list(pictures.map(\.name), "or")). \(never)"
    }
    static func cantSignIn(_ why: AccountService.Fault) -> String {
        switch why {
        case .offline: "You can't sign in right now, because this phone has no connection."
        case .away, .over: "You can't sign in right now, because our service doesn't answer."
        case .said(let words): words
        }
    }
    static func notSignedIn(_ why: AccountService.Fault) -> String {
        switch why {
        case .offline: "This phone has no connection, so nobody was signed in."
        case .away, .over: "Our service didn't answer, so nobody was signed in."
        case .said(let words): words
        }
    }
    static let notSure = "The service couldn't make sure that it's you, so nobody was signed in. Try again."
    static let noPage = "The page for signing in didn't open. Try again."
    static let noApple = "Apple didn't say who you are. Look in Settings whether this phone is signed in to your Apple Account, then try again."
    static let notOpen = "Signing in isn't open yet"
    static let notOpenBody = "You can use \(PRODUCT) without it."

    // ---------- signed in, and not connected yet ----------

    static let youAreIn = "You're signed in"
    static let putItThere = "Now put \(PRODUCT) on your computer"
    static let runsOn = "It runs on a Mac with Apple Silicon and on Windows. Open our page there and sign in with the same account, and you can download it."
    static let sendPage = "Send the page to your computer"
    static let isThere = "When it's on your computer"
    static func already(_ names: [String]) -> String {
        let shown = names.count > 3 ? names.prefix(2) + ["\(names.count - 2) other computers"] : names
        return "You already use \(PRODUCT) on \(list(Array(shown)))."
    }
    static func hello(_ person: Person, _ names: [String]) -> String {
        guard person.name != person.address, let first = person.name.split(separator: " ").first else { return already(names) }
        return "Hello, \(first). \(already(names))"
    }
    static let oneShows = "Type the number that one of them shows"

    // ---------- what has happened ----------

    static func says(_ news: SignedIn.News, connected: Bool) -> String {
        let its = switch news {
        case .ended: "Your sign-in on this phone has ended. That happens after a long time without use, or when the account was deleted."
        case .withdrawn: "You've stopped using Sign in with Apple for \(PRODUCT), so nobody is signed in on this phone now."
        case .signedOut: "You're signed out here."
        case .deleted: "Your account is deleted."
        case .deletedWithApple: "Your account is deleted. Apple still lists \(PRODUCT) in this phone's Settings, under your name and Sign in with Apple. You can remove it there."
        }
        return connected ? "\(its) This phone stays connected to your computers." : its
    }

    // ---------- the account ----------

    static let account = "Your account"
    static func withWhom(_ person: Person) -> String? {
        let with = person.with.isEmpty ? nil : "with \(list(person.with))", since = person.since.map { "since \(date($0))" }
        let words = [with, since].compactMap { $0 }.joined(separator: " ")
        return words.isEmpty ? nil : cap(words)
    }
    static let cantShow = "Your account can't be shown right now."
    static func cantShowBody(_ why: AccountService.Fault) -> String { "\(whyAway(why)) Nothing has changed, and your chats and files are on your computers as always." }
    static func itWas(_ why: AccountService.Fault, _ heard: Date) -> String { "\(whyAway(why)) This is how it was \(moment(heard))." }
    private static func whyAway(_ why: AccountService.Fault) -> String {
        switch why {
        case .offline: "This phone has no connection."
        case .away, .over: "Our service didn't answer."
        case .said(let words): words
        }
    }
    static let yourDevices = "Your devices"
    static let firstComputer = "Your first computer"
    static let notThere = "Not there yet"
    static let where_ = "You change your devices in \(PRODUCT) on a computer, under Settings and Devices."
    static func stands(_ d: Has.Device) -> String { d.online ? "Online" : d.since.map { "Offline since \(moment($0))" } ?? "Offline" }

    // ---------- what our cloud has ----------

    static let inCloud = "In our cloud"
    static func both(_ chats: Int, _ files: [Has.File], _ whose: String = "") -> String {
        list([chats > 0 ? (whose.isEmpty ? many(chats, "chat") : "\(n(chats)) \(whose)chats") : nil, files.isEmpty ? nil : many(files.count, "file") + review(files)].compactMap { $0 })
    }
    static func both(_ its: Has.Sum, _ whose: String = "") -> String { both(its.chats, its.files, whose) }
    /// Among those that the person keeps there, files aren't only for review
    static func review(_ files: [Has.File]) -> String { files.contains(where: \.stays) ? "" : " for review" }

    /// Under "In our cloud"; the website's page has the same in a sentence with it
    static func cloudHas(_ has: Has) -> String { has.sum.any ? "\(both(has.sum, "of your "))." : "None of your chats or files." }
    static func cloudLead(_ has: Has) -> String {
        let all = has.sum, only = has.computers.count == 1 && has.devices.count == 1 ? has.computers[0].name : nil
        guard all.any else {
            return if let only { "\(only) keeps everything itself. Copies of your chats go here, so that a second device can show them while \(only) is off." }
            else { "Copies of your chats go here, so that your other devices can show them while a computer is off." }
        }
        let one = all.isOne
        let whom = if let only { "so that a second device can show \(one ? "it" : "them") while \(only) is off" }
        else { "so that your other devices can show \(one ? "it while its computer" : "them while a computer") is off" }
        return "\(one ? "It’s a copy" : "They’re copies"), \(whom). Only your devices can open \(one ? "it" : "them"). We can’t."
    }
    static func ofLimit(_ limit: Double?) -> String { limit.map { "of \(size($0))" } ?? "in all" }
    static let fromEach = "From each computer"
    static func removed(_ has: Has) -> String { has.copiesOfRemoved.count > 1 ? "computers you’ve removed" : "a computer you’ve removed" }

    // ---------- how long it stays ----------

    static let howLong = "How long it stays"
    /// "About", because the service clears up once a day
    static func howLongBody(_ days: Days) -> String {
        let all = days.all
        let goes = all.contains { $0.isWeek && $0.n > 0 }, waits = all.contains { $0.kind != .stays && !$0.files.isEmpty }, kept = all.contains { $0.kind == .stays }
        let rules = [goes ? "a chat goes about 30 days after its last change" : nil, waits ? (goes ? "a file for review a day after your answer" : "a file for review goes a day after your answer") : nil].compactMap { $0 }
        return [
            rules.isEmpty ? nil : "\(cap(rules.joined(separator: ", and "))).",
            kept ? "What you chose to keep stays until you remove it." : nil,
        ].compactMap { $0 }.joined(separator: " ")
    }
    static let waits = "Waits for you", kept = "Kept"
    /// "24 December", "28 December to 3 January", "11 to 17 January"
    static func span(_ from: Date, _ to: Date) -> String {
        if from == to { return named(from) }
        let c = calendar.dateComponents([.month, .day], from: from)
        return "\(c.month == calendar.component(.month, from: to) ? "\(c.day!)" : named(from)) to \(named(to))"
    }
    static func fileGoes(_ f: Has.File) -> String {
        (f.stays ? "It stays until you remove it." : f.until.map { "It goes \(will($0))." } ?? "It waits for you, and goes a day after your answer.") + (f.whole ? "" : " Not all of it has arrived yet.")
    }

    // ---------- a device ----------

    static func added(_ d: Has.Device) -> String { "\(stands(d)).\(d.added.map { " Added on \(date($0))." } ?? "")" }
    static let phoneKeeps = "It shows your chats and lets you answer. The copies in our cloud come from your computers."
    static func deviceLead(_ its: Has.Sum, others: Int) -> String {
        if !its.any, others == 0 { return "It keeps everything itself. Our cloud has nothing from it." }
        let what: String
        if !its.any { what = "Our cloud has nothing from it." } else if its.chats == 0 { what = "Our cloud has no chats from it." } else {
            let last = its.last.map(then) ?? "", one = its.chats == 1
            what = "Our cloud has \(many(its.chats, "chat")) from it, \(size(its.inChats))\(one ? ". It was written \(last)." : " together. The last one was written \(last).")"
        }
        return what + (others > 0 ? "" : " Once you’ve added a second device, it can open what’s here while this computer is off.")
    }
    static let opens = "What your other devices can open"
    static let whileOn = "While it’s on", whileOff = "While it’s off"
    static func gets(_ its: Has.Sum, on: Bool) -> [(what: String, how: String)] {
        let name = "Files\(review(its.files))", there = its.files.count(where: \.whole)
        if on { return [("Its chats", "All of them."), (name, "All of them."), ("What you write to its agents", "It arrives at once."), ("Its other files", "They open when you press them.")] }
        return [
            ("Its chats", its.chats > 0 ? "\(many(its.chats, "chat")), as \(its.chats == 1 ? "it was" : "they were") \(its.last.map(then) ?? "")." : "None, because our cloud has no copies of them."),
            (name, there > 0 ? "\(many(there, "file")), from our cloud." : "None, because our cloud has none."),
            ("What you write to its agents", "It waits on the device you wrote it on, until both are on."),
            ("Its other files", "They open when it’s back."),
        ]
    }
    static func filesHead(_ all: [Has.File]) -> String { review(all).isEmpty ? "Files from it" : "For review from it" }
    static func filesLead(_ its: Has.Sum) -> String {
        "\(many(its.files.count, "file")), \(size(its.inFiles))" + (its.files.count > 1 ? " together. We can’t read what they’re called. A film or a picture has a small preview here too, which counts as a file of its own." : ". We can’t read what it’s called.")
    }

    // ---------- leaving ----------

    static let signOut = "Sign out"
    static let signOutBody = "This phone stays connected to your computers, unless you disconnect it too."
    static let signOutBodyAlone = "You can sign in again at any time."
    static let signOutToo = "Sign out and disconnect"
    static func notSignedOut(_ why: AccountService.Fault) -> String {
        switch why {
        case .offline: "That didn’t work, because this phone has no connection. You’re still signed in."
        case .away, .over: "That didn’t work, because our service didn’t answer. You’re still signed in."
        case .said(let words): "\(words) You’re still signed in."
        }
    }

    static let delete = "Delete account"
    static let deleteTitle = "Delete your account?"
    static let deleteLead = "It's deleted right away, and you can't get it back."
    static let goes = "What goes", stays = "What stays"
    static func ofYou(_ person: Person) -> String { cap(list(["your name", person.address.isEmpty ? nil : "your address", person.picture == nil ? nil : "your picture"].compactMap { $0 })) }
    static func yourLogin(_ with: [String]) -> String { with.isEmpty ? "Your login" : "Your login with \(list(with))" }
    static func yourLoginBody(_ with: [String]) -> String {
        "You're signed out on this phone and in every browser." + (with.contains(Login.apple.name) ? " When you press \(delete), Apple asks you once more." : "")
    }
    static let copiesGo = "The sealed copies in our cloud"
    static let rings = "Notifications"
    static let ringsBody = "Your phones get none any more, because our cloud sends them."
    static func onComputers(_ names: [String]) -> String { names.count == 1 ? "Everything on \(names[0])" : "Everything on your computers" }
    static func onComputersBody(_ k: Int) -> String { k > 1 ? "They stay connected with each other." : "Your chats, files and agents stay there." }
    static let listStays = "The list of your devices"
    static let listStaysBody = "Our service needs it to connect them. It goes once no computer is on it any more."
    static let phoneStays = "This phone's connection"
    static let phoneStaysBody = "It stays connected to your computers."
    /// Of a computer that hasn't been there for a while
    static func mayBeNewest(_ d: Has.Device) -> String { "\(d.name) was last online \(d.since.map(then) ?? "a while ago"). The copies in our cloud may be the newest of its chats." }
    static func removedGo(_ has: Has) -> String { "\(both(Has.Sum(has.copiesOfRemoved))) in our cloud \(Has.Sum(has.copiesOfRemoved).isOne ? "is" : "are") from \(removed(has)). There may be no other copy." }
    static let deleting = "Deleting"
    static func notDeleted(_ why: AccountService.Fault) -> String {
        switch why {
        case .offline: "This phone has no connection, so nothing was deleted."
        // It may have come that far
        case .away, .over: "Our service didn't answer, so your account is probably still there. Try again."
        case .said(let words): words
        }
    }
}

// Numbers, sizes and times as the website's page writes them
nonisolated extension A {
    static let calendar = Calendar(identifier: .gregorian)
    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    private static let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    static func n(_ x: Int) -> String { x.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en"))) }
    static func many(_ x: Int, _ one: String) -> String { "\(n(x)) \(one)\(x == 1 ? "" : "s")" }
    static func cap(_ words: String) -> String { words.prefix(1).uppercased() + words.dropFirst() }
    static func list(_ words: [String], _ and: String = "and") -> String { words.count < 2 ? words.joined() : "\(words.dropLast().joined(separator: ", ")) \(and) \(words.last!)" }

    /// 1 GB has 1,000 MB, as a computer shows the size of a file
    static func size(_ bytes: Double) -> String {
        let (unit, per) = bytes >= 999.5e6 ? ("GB", 1e9) : bytes >= 999.5e3 ? ("MB", 1e6) : ("KB", 1e3)
        let x = max(bytes / per, unit == "KB" ? 1 : 0)
        return "\(String(format: x < 9.95 && unit != "KB" ? "%.1f" : "%.0f", x).replacing(".0", with: ""))\u{a0}\(unit)"
    }

    /// How many days it was before today, by the calendar here
    static func daysAgo(_ at: Date) -> Int { Int((calendar.startOfDay(for: .now).timeIntervalSince(calendar.startOfDay(for: at)) / 86400).rounded()) }
    static func clock(_ at: Date) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: at)
        return String(format: "%02d:%02d", c.hour!, c.minute!)
    }
    static func month(_ at: Date) -> String { months[calendar.component(.month, from: at) - 1] }
    static func named(_ at: Date) -> String { "\(calendar.component(.day, from: at))\u{a0}\(month(at))" }
    /// With its year when that is another one
    static func date(_ at: Date) -> String {
        let year = calendar.component(.year, from: at)
        return year == calendar.component(.year, from: .now) ? named(at) : "\(named(at))\u{a0}\(year)"
    }
    static func weekday(_ at: Date) -> String { days[calendar.component(.weekday, from: at) - 1] }
    /// When it was: "yesterday, 22:09"
    static func moment(_ at: Date) -> String {
        let days = daysAgo(at)
        return "\(days <= 0 ? "today" : days == 1 ? "yesterday" : days < 7 ? weekday(at) : date(at)),\u{a0}\(clock(at))"
    }
    /// The same for what happened then: "on Tuesday, 22:09"
    static func then(_ at: Date) -> String { daysAgo(at) > 1 ? "on \(moment(at))" : moment(at) }
    /// When it will be: "tomorrow at 09:20"
    static func will(_ at: Date) -> String {
        let days = -daysAgo(at)
        return "\(days <= 0 ? "today" : days == 1 ? "tomorrow" : "on \(named(at))") at\u{a0}\(clock(at))"
    }
}
