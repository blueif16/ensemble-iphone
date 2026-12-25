import CryptoKit
import Foundation

/// The photos and files on their way from this phone. Each lies in a folder of its own (`about`, `seen`, and its sealed parts), so it is still there after
/// the app was closed, and goes on where it stopped. It goes up as soon as it is ready, also before the message is sent: it is sealed with a key that nobody
/// else has until then. The message goes once all of its files are up (Core/Outbox.swift).
@Observable
final class Parcels {
    private(set) var all: [String: Parcel] = [:]
    /// What stands in a message that isn't sent yet, by the name its files have in `Keep`: `with:CHAT`, `with:new`, `with:WORKFLOW`
    private var chosen: [String: [String]] = [:]
    /// The service takes no more from these devices today. It goes on by itself
    private(set) var isUsedUp = false
    /// Nobody is signed in on these devices, so it takes none at all
    @ObservationIgnored private var isSignedOut = false
    /// How much has gone of the parts under way
    private var gone: [String: Int] = [:]

    @ObservationIgnored weak var phone: Phone!
    @ObservationIgnored let handed: Handed?
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let typed: Typed
    @ObservationIgnored private let carrier: (any Carries)?
    @ObservationIgnored private var making: Set<String> = []
    @ObservationIgnored private var last: Task<Void, Never>?
    @ObservationIgnored private var asking: Set<String> = []
    /// Those that iOS has all the missing parts of, with the connection and the computer that the service was told then. It isn't told again meanwhile
    @ObservationIgnored private var goesUp: [String: String] = [:]
    /// Those the service didn't keep, though it had been told of them
    @ObservationIgnored private var lost: Set<String> = []
    @ObservationIgnored private var pause: Task<Void, Never>?
    @ObservationIgnored private var wait = 2.0

    /// Without a carrier nothing can be sent from here: an example, a trial
    init(_ folder: URL, _ typed: Typed, _ carrier: (any Carries)?, _ handed: Handed?) {
        (self.folder, self.typed, self.carrier, self.handed) = (folder, typed, carrier, handed)
        carrier?.heard = { [weak self] in self?.hear($0) }
        carrier?.woke = { [weak self] in await self?.woke() }
    }

    /// Once the outbox is read, which names the files of what waits there
    func read() {
        if typed.isClosed { return }
        for k in typed.keys("with:") { chosen[k] = typed[k]?.list?.compactMap(\.string) }
        for one in Self.inside(folder) {
            let its = (try? Data(contentsOf: one.appending(path: "about"))).flatMap { try? JSONDecoder().decode(Parcel.self, from: $0) }
            // One that was taken out while it still came has nothing that says what it is
            if let its { all[its.id] = its } else { try? FileManager.default.removeItem(at: one) }
        }
        sweep()
        for p in all.values where p.bytes == nil && p.error == nil { make(p.id) }
    }

    // ---------- choosing ----------

    /// Whether this phone can send any at all
    var isOff: Bool { carrier == nil || !phone.account.may }

    /// The files of a message that isn't sent yet
    func of(_ draft: String) -> [Parcel] { (chosen[draft] ?? []).compactMap { all[$0] } }

    /// Why they can't be sent as they are, in words. Nothing when they can
    func objects(_ draft: String, for c: Computer) -> String? {
        let its = of(draft), most = (c.takes ?? Takes()).count
        if its.isEmpty { return nil }
        return refuses(c) ?? its.lazy.compactMap(\.error).first?.words ?? (its.count > most ? W.tooMany(most) : nil)
    }

    /// An older computer would take the words and say nothing of the files
    func refuses(_ c: Computer) -> String? { c.live && c.takes == nil ? W.filesNeedUpdate(c.called) : nil }

    /// One more for this message. `bring` puts it into a folder and says where it is, which may take a while: it may have to come out of iCloud first
    @discardableResult
    func add(to draft: String, for c: Computer, called name: String = "", look: Ready.Look = .other, _ bring: @escaping @Sendable (URL) async throws -> URL) -> String {
        let p = Parcel(name: name, look: look, to: c.id), given = given(p.id)
        begin(p, Task.detached { try await bring(given) })
        put((chosen[draft] ?? []) + [p.id], draft)
        return p.id
    }

    func remove(_ id: String, from draft: String) {
        put((chosen[draft] ?? []).filter { $0 != id }, draft)
        sweep()
    }

    /// The message is sent: they are its files now
    func take(_ draft: String, for c: Computer) -> [String] {
        let its = of(draft).map(\.id)
        put([], draft)
        for id in its where all[id]?.to != c.id { change(id) { $0.to = c.id } }
        go()
        return its
    }

    /// The message was taken back: its files stand in the draft again, before what was chosen since. To be called before it leaves the outbox
    func again(_ ids: [String], in draft: String) { put(ids + (chosen[draft] ?? []), draft) }

    private func put(_ ids: [String], _ draft: String) {
        chosen[draft] = ids.isEmpty ? nil : ids
        typed.set(draft, .list(ids.map(JSON.string)))
    }

    // ---------- how they stand ----------

    func state(_ p: Parcel) -> FileState {
        if let error = p.error { return .bad(error.words.isEmpty ? W.notUp : error.words) }
        if p.bytes == nil { return .making }
        return isThere(p) ? .there : .going(share([p]))
    }

    /// How much of a message's files is up, 0 to 99. Nothing when all of it is
    func share(of ids: [String]?) -> Int? {
        let its = (ids ?? []).compactMap { all[$0] }
        return its.allSatisfy(isThere) ? nil : share(its)
    }

    private func isThere(_ p: Parcel) -> Bool { p.isThere(phone.account.known?.id) }

    private func share(_ its: [Parcel]) -> Int {
        let whole = its.reduce(0) { $0 + $1.sealed }
        let up = its.reduce(0) { sum, p in sum + (0..<p.parts).reduce(0) { $0 + (p.up.contains($1) ? p.size(of: $1) : gone["\(p.id)/\($1)"] ?? 0) } }
        return whole == 0 ? 0 : min(99, up * 100 / whole)
    }

    /// As the message names them, in its order; nothing while one of them isn't up. Throws why one can't go
    func named(_ ids: [String], for c: Computer) throws -> JSON? {
        if let words = refuses(c) { throw Refused(code: "failed", words: words) }
        let its = ids.compactMap { all[$0] }
        if let error = its.lazy.compactMap(\.error).first { throw error }
        if its.count < ids.count { throw Refused(code: "failed", words: W.cantRead) }
        return its.allSatisfy(isThere) ? .list(its.map(\.named)) : nil
    }

    /// What a photo or a film looks like
    func picture(of p: Parcel) -> URL? { p.seen.map { place(p.id).appending(path: "seen").appending(path: $0) } }

    // ---------- on the disk ----------

    private func place(_ id: String) -> URL { folder.appending(path: id) }
    /// Where the file itself lies until it is sealed
    private func given(_ id: String) -> URL { place(id).appending(path: "given") }
    private nonisolated static func inside(_ folder: URL) -> [URL] { (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] }

    private func change(_ id: String, _ how: (inout Parcel) -> Void) {
        guard var p = all[id] else { return }
        how(&p)
        keep(p)
    }

    private func keep(_ p: Parcel) {
        if all[p.id] == p { return }
        all[p.id] = p
        try? JSONEncoder().encode(p).write(to: place(p.id).appending(path: "about"), options: Handed.closed)
    }

    /// What no message names any more goes: from the phone, and what the service has of it
    func sweep() {
        if all.isEmpty || typed.isClosed { return }
        let named = Set(chosen.values.joined()).union(phone.outbox.every.flatMap { $0.files ?? [] })
        for p in all.values where !named.contains(p.id) {
            all[p.id] = nil
            goesUp[p.id] = nil
            lost.remove(p.id)
            for part in 0..<p.parts { gone["\(p.id)/\(part)"] = nil }
            carrier?.stop(p.id)
            try? FileManager.default.removeItem(at: place(p.id))
            if p.told != nil { typed.set("dropped", .list((typed["dropped"]?.list ?? []) + [.string(p.id)])) }
        }
        drop()
    }

    /// This phone is disconnected: what was chosen goes, and what the service has of it goes there with the phone. What waits for the computer goes with the
    /// outbox, right after this
    func forget() {
        chosen = [:]
        for id in all.keys { change(id) { $0.told = nil } }
        handed?.clear()
        sweep()
    }

    // ---------- made ready ----------

    /// Less than this is never left free on the phone
    private nonisolated static let spare = 200 << 20

    /// `brought`: its file is still coming. Else it lies where it belongs already
    private func begin(_ p: Parcel, _ brought: Task<URL, any Error>? = nil) {
        try? FileManager.default.createDirectory(at: place(p.id), withIntermediateDirectories: true)
        keep(p)
        make(p.id, brought)
    }

    // Several come at once, and as soon as they are here they are made ready one after the other: a large photo needs much memory while it is drawn
    private func make(_ id: String, _ brought: Task<URL, any Error>? = nil) {
        making.insert(id)
        Task {
            let file = await brought?.result, before = last
            let its = Task {
                await before?.value
                await makes(id, file)
            }
            last = its
            await its.value
            making.remove(id)
            // Taken out meanwhile, and what was written since goes too
            if all[id] == nil { try? FileManager.default.removeItem(at: place(id)) }
        }
    }

    private func makes(_ id: String, _ file: Result<URL, any Error>?) async {
        guard let p = all[id] else { return }
        let place = place(id)
        do {
            let its = try await Self.ready(place, phone.whose(Device(id: p.to, name: "")).takes ?? Takes(), try file?.get())
            // It is seen before it is sealed, which takes a long film its time
            change(id) { ($0.name, $0.look, $0.seconds, $0.seen) = (its.name, its.look, its.seconds, its.small == nil ? nil : Ready.renamed(its.name, "jpg")) }
            let bytes = try await p.seal(its.file, into: place)
            change(id) { $0.bytes = bytes }
            for one in ["given", "made"] { try? FileManager.default.removeItem(at: place.appending(path: one)) }
            go()
        } catch {
            if all[id] == nil { return }
            for one in Self.inside(place) where !["about", "seen"].contains(one.lastPathComponent) { try? FileManager.default.removeItem(at: one) }
            faults.error("a file can't be made ready: \(error)")
            refuse(id, error as? Refused ?? Refused(code: "failed", words: (error as? CocoaError)?.code == .fileWriteOutOfSpace ? W.noSpace : W.cantRead))
        }
    }

    @concurrent private nonisolated static func ready(_ place: URL, _ takes: Takes, _ file: URL?) async throws -> Ready.Made {
        // Without `file`: iOS had ended the app in the middle of it, and it is begun anew
        guard let file = file ?? inside(place.appending(path: "given")).first else { throw CocoaError(.fileNoSuchFile) }
        guard takes.fits(file) else { throw Refused(code: "too_large", words: takes.tooLarge(file.lastPathComponent)) }
        let its = try file.resourceValues(forKeys: [.fileSizeKey, .volumeAvailableCapacityForImportantUsageKey])
        guard its.fileSize != 0 else { throw Refused(code: "failed", words: W.emptyFile) }
        // It lies here once more as it is made, and once more sealed
        guard its.volumeAvailableCapacityForImportantUsage ?? .max > Int64(2 * (its.fileSize ?? 0) + spare) else { throw Refused(code: "failed", words: W.noSpace) }
        let folder = place.appending(path: "made")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let made = try await Ready.make(file, into: folder)
        guard takes.fits(made.file) else { throw Refused(code: "too_large", words: takes.tooLarge(file.lastPathComponent)) }
        if let small = made.small {
            let seen = place.appending(path: "seen")
            try FileManager.default.createDirectory(at: seen, withIntermediateDirectories: true)
            try small.write(to: seen.appending(path: Ready.renamed(made.name, "jpg")), options: Handed.closed)
        }
        return made
    }

    // ---------- up ----------

    /// What isn't up yet: the service is told of it, says what it has, and gets the rest. At each new connection, and when there is something new here
    func go() {
        guard phone.account.may, let room = phone.account.room else { return }
        drop()
        if !all.values.contains(where: isOwed) { isSignedOut = false }
        for p in all.values where isOwed(p) && !asking.contains(p.id) && goesUp[p.id] != "\(room.session)/\(p.to)" && phone.computers.contains(where: { $0.id == p.to }) {
            asking.insert(p.id)
            Task {
                await tell(p, room)
                asking.remove(p.id)
                // Another computer was picked meanwhile
                if let now = all[p.id], now.to != p.to { go() }
            }
        }
    }

    // Whether somebody is signed in, and whether there is room, can be another by the next connection
    private func isOwed(_ p: Parcel) -> Bool { p.bytes != nil && (p.error == nil || ["nobody", "full"].contains(p.error?.code)) && !isThere(p) }

    private func tell(_ p: Parcel, _ room: Room) async {
        let ticket = Data(SHA256.hash(data: Data(p.ticket.utf8))).b64
        do {
            let its = try await phone.askWorkspace("file.put", ["file": .string(p.id), "to": .string(p.to), "bytes": .number(Double(p.sealed)), "ticket": .string(ticket)])
            (isUsedUp, isSignedOut) = (false, false)
            change(p.id) { ($0.error, $0.told, $0.up, $0.until) = (nil, p.place(room.workspace), Set((its["up"]?.list ?? []).compactMap(\.int)), its["until"]?.number ?? 0) }
            guard let carrier else { return }
            let under = await carrier.names()
            guard let now = all[p.id] else { return }
            for part in 0..<now.parts where !now.up.contains(part) && !under.contains("\(p.id)/\(part)") {
                var request = URLRequest(url: room.service.appending(path: "v1/w/\(room.workspace)/from-phones/\(p.id)/\(part)"))
                request.httpMethod = "PUT"
                request.setValue("Bearer \(p.ticket)", forHTTPHeaderField: "authorization")
                // Behind the others iOS would let it wait. One part goes in the seconds there are
                carrier.put(place(p.id).appending(path: "\(part)"), request, atOnce: !phone.isInFront && now.parts == 1)
            }
            goesUp[p.id] = "\(room.session)/\(p.to)"
            came(p.id)
        } catch {
            switch (error as? Refused)?.code {
            case "away", "lost", "closed": break // at the next connection
            case "used_up":
                isUsedUp = true
                later()
            case "full": refuse(p.id, Refused(code: "full", words: W.cloudFull))
            case "nobody":
                isSignedOut = true
                refuse(p.id, Refused(code: "nobody", words: W.nobodyIn))
            default: refuse(p.id, Refused(code: "failed", words: W.notUp))
            }
        }
    }

    private func hear(_ e: Carried) {
        switch e {
        case .sent(let name, let bytes):
            let id = String(name.prefix(32))
            // A change on the screen for each per cent, and not for each packet
            if let p = all[id], p.sealed > 0, (gone[name] ?? 0) * 100 / p.sealed != bytes * 100 / p.sealed { gone[name] = bytes }
        case .ended(let name, let status):
            let id = String(name.prefix(32))
            gone[name] = nil
            if ![200, 201].contains(status) { goesUp[id] = nil }
            guard let p = all[id], p.error == nil, let part = Int(name.dropFirst(33)) else { return }
            switch status {
            case 200, 201:
                change(id) { $0.up.insert(part) }
                lost.remove(id)
                wait = 2
                came(id)
            case 403, 404, 410:
                // The service doesn't keep it any more. It is told anew, once; the other parts say the same meanwhile
                if p.told == nil { return }
                change(id) { $0.told = nil }
                if lost.insert(id).inserted { go() } else { refuse(id, Refused(code: "failed", words: W.notUp)) }
            case 413: refuse(id, Refused(code: "failed", words: W.notUp))
            default: later()
            }
        case .all: break
        }
    }

    /// All of it is there: what waited for it goes
    private func came(_ id: String) { if let p = all[id], isThere(p) { phone.outbox.flush(phone.whose(Device(id: p.to, name: ""))) } }

    private func refuse(_ id: String, _ why: Refused) {
        change(id) { $0.error = why }
        // The message says so
        if let p = all[id] { phone.outbox.flush(phone.whose(Device(id: p.to, name: ""))) }
    }

    // It broke off, or the service had a bad moment. While the app is closed there is no room to tell, and the next opening does it
    private func later() {
        guard pause == nil else { return }
        pause = Task {
            try? await Task.sleep(for: .seconds(wait))
            (pause, wait) = (nil, min(wait * 2, 300))
            go()
        }
    }

    /// The person wants a message that was refused to go again: the service says anew what it has
    func retry(_ ids: [String]) {
        for id in ids where all[id]?.bytes != nil {
            lost.remove(id)
            goesUp[id] = nil
            change(id) { ($0.error, $0.told) = (nil, nil) }
        }
        go()
    }

    private func drop() {
        guard let files = typed["dropped"], phone.account.room != nil else { return }
        typed.set("dropped", nil)
        Task {
            do { try await phone.askWorkspace("file.drop", ["files": files]) } catch let why as Refused where why.code == "away" || why.code == "lost" {
                typed.set("dropped", .list((files.list ?? []) + (typed["dropped"]?.list ?? [])))
            } catch {} // else they go when their time is over
        }
    }

    // ---------- behind the others ----------

    /// Something is made ready, told, or on its way by the app itself: a few seconds more and it is done
    var isBusy: Bool { !making.isEmpty || !asking.isEmpty || carrier?.isBusy == true }

    /// The app sleeps now
    func leave() {
        carrier?.leave()
        hand()
    }

    // The files are up, or the share sheet has something: what waits goes out, within the half minute that iOS gives
    private func woke() async {
        let until = Date.now + 18
        await phone.briefly(within: .seconds(8)) {
            takeIn()
            while .now < until, isBusy || phone.outbox.goes || (phone.account.room == nil && all.values.contains(where: isOwed)) { try? await Task.sleep(for: .milliseconds(200)) }
        }
    }

    // ---------- the share sheet ----------

    /// What was shared becomes messages that wait here like any other
    func takeIn() {
        guard let handed, !typed.isClosed else { return }
        handed.sweep()
        for m in handed.messages {
            // Its folder is still there when iOS ended the app right here the last time
            if !phone.outbox.every.contains(where: { $0.id == m.id }) {
                phone.outbox.take(m, m.files.map { file in
                    let p = Parcel(to: m.computer)
                    _ = try? Handed.copy(handed.whole(m.id).appending(path: file), into: given(p.id))
                    begin(p)
                    return p.id
                })
            }
            handed.remove(m.id)
        }
    }

    /// Where the sheet can send to: the last chats, as far as the phone may keep them
    func hand() {
        guard let handed else { return }
        guard let known = phone.account.known, phone.account.barred == nil, !phone.computers.isEmpty else { return handed.to = nil }
        let had = handed.to
        let chats: [Handed.To.Chat] = if phone.keep.none { [] } else if phone.known.contains(.chats) {
            phone.chats.lazy.filter { !$0.settled }.prefix(8).map { Handed.To.Chat(id: $0.id, title: $0.title, agent: $0.agent, computer: Far.placeOf($0.id)) }
        } else { had?.account == known.id ? had?.chats ?? [] : [] }
        handed.to = Handed.To(
            account: known.id, service: phone.account.room?.service ?? had?.service ?? Service.standard, may: phone.account.may, isSignedOut: isSignedOut,
            computers: phone.computers.map { Handed.To.Computer(id: $0.id, name: $0.name, takes: $0.takes ?? Takes()) },
            chats: chats.filter { chat in phone.computers.contains { $0.id == chat.computer } })
    }
}
