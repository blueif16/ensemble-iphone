import SwiftUI

/// What is true of the connection to the computers in front, only when it lasts: to one (`of`), else to all
enum Strip {
    /// Those for which something has lasted, of the computers in front
    static func lasts(_ phone: Phone, _ of: Computer?) -> [Computer] {
        (of.map { [$0] } ?? phone.computers).filter { $0.listed && ($0.why != nil || $0.state == .newer || $0.state == .older) }
    }

    /// None of the person's computers is there, and that has lasted: no agent is at work, and the heron in the Inbox sleeps
    static func sleeps(_ phone: Phone) -> Bool { lasts(phone, nil).count(where: { $0.why != .soon }) == phone.computers.count(where: \.listed) }

    /// What it says, and what more there is to it
    static func says(_ phone: Phone, _ of: Computer?) -> (title: String, more: String)? {
        let lasts = lasts(phone, of), gone = lasts.filter { $0.why != .soon }
        if lasts.isEmpty { return nil }
        if gone.isEmpty { return (lasts.count == 1 && !lasts[0].called.isEmpty ? W.connectingTo(lasts[0].name) : W.connecting, "") }
        return away(gone, phone, of)
    }

    private static func away(_ gone: [Computer], _ phone: Phone, _ of: Computer?) -> (String, String) {
        let c = gone[0], front = (of.map { [$0] } ?? phone.computers).filter(\.listed)
        let several = phone.computers.count > 1
        let kept = phone.outbox.list.filter { $0.error == nil }.map(phone.outbox.whose).filter { k in gone.contains { $0.id == k.id } }
        var whose: [Computer] = []
        for k in kept where !whose.contains(where: { $0 === k }) { whose.append(k) }
        let goes = kept.isEmpty ? nil : W.kept(kept.count, gone.count > 1 ? whose.map(\.name) : [])
        let heard = gone.compactMap(\.heard).max()
        func seen(_ at: Date?) -> String? { at.map { W.seenAt(W.hour($0)) } }
        func all(_ title: String, _ more: String?...) -> (String, String) { (title, more.compactMap(\.self).joined(separator: " ")) }

        if c.why == .offline { return all(W.offline, seen(heard), goes) }
        let cant = gone.contains(where: \.damaged) ? W.copyDamaged : nil
        // Out of its copies everything is as it was when the computer went
        if !several { return all(W.offNamed(c.name), cant ?? seen(c.off ? [heard, c.since].compactMap(\.self).max() : heard), goes) }
        if gone.count == 1 {
            if c.state == .newer { return all(W.newerTitle(c.name), W.newerBody) }
            if c.state == .older { return all(W.olderTitle(c.name), W.olderBody) }
            return all(c.off ? W.offlineSince(c.name, c.since.map(W.hour)) : W.cantReach(c.name), cant ?? (c.off ? nil : seen(heard)), goes)
        }
        let each = gone.map { c in c.off ? c.since.map { W.nameSince(c.name, W.hour($0)) } ?? c.name : c.name }.joined(separator: " · ")
        return all(gone.count == front.count ? W.offAll : W.offSome(gone.count), "\(each).", cant, goes)
    }
}

/// The same in the pill: over the foot of a page that is about one computer, where it stands by itself (`.foot`), and over the places for all of them
struct AwayPill: View {
    var all = false
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let of = all ? nil : ways.about(phone)
        if all || of != nil, let (title, more) = Strip.says(phone, of) {
            GoesOn(title, more, in: .ink2, lines: 4) { OffMark() }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.updatesFrequently)
                .transition(.floats(still: still))
        }
    }
}
