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
        case .login(let words), .said(let words): words
        }
    }
    /// `deletes`: somebody signs in once more, so that their account can be deleted
    static func notSignedIn(_ why: AccountService.Fault, deletes: Bool = false) -> String {
        let so = deletes ? "nothing was deleted" : "nobody was signed in"
        return switch why {
        case .offline: "This phone has no connection, so \(so)."
        case .away, .over: "Our service didn't answer, so \(so)."
        case .login(let words), .said(let words): words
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
        case .ended: "Your sign-in on this phone has ended. That happens after a long time without use, when a phone was taken off your devices, or when the account was deleted."
        case .withdrawn: "You've stopped using Sign in with Apple for \(PRODUCT), so nobody is signed in on this phone now."
        case .signedOut: "You’re signed out."
        case .deleted: "Your account is deleted."
        case .deletedWithApple: "Your account is deleted. Apple still lists \(PRODUCT) in this phone's Settings, under your name and Sign in with Apple. You can remove it there."
        }
        return connected ? "\(its) This phone stays connected to your computers." : its
    }

    // ---------- the account ----------

    static let account = "Your account"
    static func cantShow(_ why: AccountService.Fault) -> String { whyAway(why).replacing(/\.$/, with: "") }
    static let cantShowBody = "Your chats and files are on your computers as always."
    static func itWas(_ why: AccountService.Fault, _ heard: Date) -> String { "\(whyAway(why)) This is from \(moment(heard))." }
    private static func whyAway(_ why: AccountService.Fault) -> String {
        switch why {
        case .offline: "This phone has no connection."
        case .away, .over: "Our service didn’t answer."
        case .login(let words), .said(let words): words
        }
    }
    static let devices = "Devices"
    static let firstComputer = "Your first computer"
    static let notThere = "Not there yet"
    static let where_ = "You change your devices in \(PRODUCT) on a computer: click the person beside the gear."
    static func stands(_ d: Has.Device) -> String { d.online ? "Online" : d.since.map { cap(moment($0)) } ?? "Offline" }

    // ---------- what our cloud has ----------

    static let inCloud = "In our cloud"
    static func both(_ chats: Int, _ files: Int) -> String { [chats > 0 ? many(chats, "chat") : nil, files > 0 ? many(files, "file") : nil].compactMap { $0 }.joined(separator: ", ") }
    static func both(_ its: Has.Sum) -> String { both(its.chats, its.files.count) }

    /// Under "In our cloud"
    static func cloudHas(_ has: Has) -> String { has.sum.any ? both(has.sum) : much(has) }
    static let onlyYours = "Only your devices can open what’s there."
    /// How much of the room is used
    static func much(_ has: Has) -> String { "\(has.used > 0 ? size(has.used) : "Nothing") \(has.limit.map { "of \(size($0))" } ?? (has.used > 0 ? "in all" : "yet"))" }
    static let fromEach = "From each computer"
    static func removed(_ has: Has) -> String { has.copiesOfRemoved.count > 1 ? "removed computers" : "a removed computer" }

    // ---------- what leaves when ----------

    static let whatLeaves = "What leaves when"
    static func whatLeavesBody(_ days: Days) -> String {
        let here = days.all.first { $0.kind == .stays }.map { " Kept here too: \(both($0.n, $0.files.count))." }
        return "A chat leaves 30 days after its last change. Your computers keep everything.\(here ?? "")"
    }
    static let waits = "Waits for you", kept = "Kept"
    /// "24 December", "28 December to 3 January", "11 to 17 January"
    static func span(_ from: Date, _ to: Date) -> String {
        if from == to { return named(from) }
        let c = calendar.dateComponents([.month, .day], from: from)
        return "\(c.month == calendar.component(.month, from: to) ? "\(c.day!)" : named(from)) to \(named(to))"
    }
    static func leaves(_ at: Date) -> String {
        let days = -daysAgo(at)
        return "Leaves \(days <= 0 ? "today" : days == 1 ? "tomorrow" : short(at))"
    }
    static func stands(_ f: Has.File) -> String { !f.whole ? "Still uploading" : f.stays ? kept : f.until.map(leaves) ?? waits }

    // ---------- a device ----------

    static func added(_ d: Has.Device) -> String {
        (d.online ? "Online." : d.since.map { "Last online \(then($0))." } ?? "Offline.") + (d.added.map { " Added on \(date($0))." } ?? "")
    }
    static let phoneKeeps = "It shows your chats and lets you answer. The copies in our cloud come from your computers."
    static func deviceLead(_ its: Has.Sum) -> String {
        guard its.any else { return "Our cloud has nothing from it." }
        guard its.chats > 0 else { return "Our cloud has no chats from it." }
        let last = its.last.map(then) ?? "", one = its.chats == 1
        return "Our cloud has \(many(its.chats, "chat")) from it, \(size(its.inChats))\(one ? ". It was written \(last)." : " together. The last one was written \(last).")"
    }
    static let opens = "What your other devices can open"
    static let whileOn = "While it’s on", whileOff = "While it’s off"
    static func gets(_ its: Has.Sum, on: Bool) -> [(what: String, how: String)] {
        let there = its.files.count(where: \.whole)
        if on { return [("Its chats", "All of them."), (files, "All of them."), ("What you write to its agents", "It arrives at once."), ("Its other files", "They open when you press them.")] }
        return [
            ("Its chats", its.chats > 0 ? "\(many(its.chats, "chat")), as \(its.chats == 1 ? "it was" : "they were") \(its.last.map(then) ?? "")." : "None, because our cloud has no copies of them."),
            (files, there > 0 ? "\(many(there, "file")), from our cloud." : "None, because our cloud has none."),
            ("What you write to its agents", "It waits on the device you wrote it on, until both are on."),
            ("Its other files", "They open when it’s back."),
        ]
    }
    static let files = "Files"
    static func filesLead(_ its: Has.Sum) -> String {
        "\(many(its.files.count, "file")), \(size(its.inFiles))" + (its.files.count > 1 ? " together. We can’t read what they’re called." : ". We can’t read what it’s called.")
    }

    // ---------- leaving ----------

    static let signOut = "Sign out"
    static let signOutBody = "This phone stays connected to your computers, unless you disconnect it too."
    static let signOutBodyAlone = "You can sign in again at any time."
    static let signOutToo = "Sign out and disconnect"
    static func notSignedOut(_ why: AccountService.Fault) -> String { "\(whyAway(why)) You’re still signed in." }

    static let delete = "Delete account"
    static let deleteTitle = "Delete your account?"
    static let deleteLead = "It’s deleted right away, and you can’t get it back."
    static let goes = "What goes", stays = "What stays"
    static func ofYou(_ person: Person) -> String { cap(list(["your name", person.address.isEmpty ? nil : "your address", person.picture == nil ? nil : "your picture"].compactMap { $0 })) }
    static func yourLogin(_ with: [String]) -> String { with.isEmpty ? "Your login" : "Your login with \(list(with))" }
    static func yourLoginBody(_ with: [String]) -> String {
        "You’re signed out in every browser and on every phone." + (with.contains(Login.apple.name) ? " When you press \(delete), Apple asks you once more." : "")
    }
    static let copiesGo = "The sealed copies in our cloud"
    static let linksGo = "Your links to look and comment"
    static let linksGoBody = "They stop working, and what others wrote there goes too."
    static let rings = "Notifications"
    static let ringsBody = "Your phones get none any more, because our cloud sends them."
    static func onComputers(_ names: [String]) -> String { names.count == 1 ? "Everything on \(names[0])" : "Everything on your computers" }
    static func onComputersBody(devices: Int) -> String { devices > 1 ? "Your devices stay connected with each other." : "Your chats, files and agents stay there." }
    static let listStays = "The list of your devices"
    static let listStaysBody = "Our service needs it to connect them. It goes once no computer is on it any more."
    static let boardsStay = "Boards that you share"
    static let boardsStayBody = "Whoever is on one can go on with it. It goes 31 days after its last use, or when you stop sharing it in \(PRODUCT)."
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
        case .away, .over: "Our service didn’t answer, so your account is probably still there. Try again."
        case .login(let words): "\(words) Your account is deleted right after that."
        case .said(let words): words
        }
    }
    /// They signed in once more to delete the account, and it was another one
    static func another(than person: Person) -> String {
        let with = person.with.isEmpty ? "" : " with \(list(person.with, "or"))"
        return "You signed in to another account, so nothing was deleted. To delete this one, sign in as \(person.address.isEmpty ? person.name : person.address)\(with)."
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
    /// "28 Dec", as a browser writes it for "en-GB", for a day within weeks from now
    static func short(_ at: Date) -> String {
        let month = month(at)
        return "\(calendar.component(.day, from: at))\u{a0}\(month == "September" ? "Sept" : String(month.prefix(3)))"
    }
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
}
