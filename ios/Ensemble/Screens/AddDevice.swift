import SwiftUI

/// Adding a device from a phone that may do everything, as the account on a computer does: a number to type on the new device, and beside it the
/// code that a phone's camera reads. The computer makes both and lets in whoever comes with them; nothing is asked here.
struct AddDeviceScreen: View {
    @Environment(Phone.self) private var phone
    @State private var shows = Shows.moment
    /// The computer that made the number: any that is on can
    @State private var by: Computer?
    /// The devices there were before it
    @State private var had: Set<String> = []
    /// Rises with each new number, so that what was asked for the one before counts no more
    @State private var turn = 0

    enum Shows: Equatable {
        case moment, number(Invitation), again(title: String, words: String), came(name: String)
    }
    struct Invitation: Equatable {
        let id: JSON, number: String, until: Date, side: Int, dark: [Bool]
    }

    var body: some View {
        Paper {
            VStack(alignment: .leading, spacing: 0) {
                switch shows {
                case .moment: about(W.addDevice, isAway ? W.addNeeds : W.oneMoment)
                case .number(let made):
                    about(W.addDevice, W.addHow)
                    Text(W.spaced(made.number)).type(.screen).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(.ink).padding(.top, 28)
                        .accessibilityLabel(made.number.map(String.init).joined(separator: " "))
                    Squares(side: made.side, dark: made.dark).padding(.top, 20).padding(.bottom, 4)
                    Text(W.addOnce).type(.small).foregroundStyle(.ink2).padding(.vertical, 12)
                    Button(W.newNumber, action: again).buttonStyle(LinkButton())
                case .again(let title, let words):
                    about(title, words).announced(title)
                    Button(W.newNumber, action: again).buttonStyle(MainButton(wide: true)).padding(.top, 24)
                case .came(let name):
                    about(W.addCame(name), W.addMay).announced(W.addCame(name))
                    Button(W.addAnother, action: again).buttonStyle(LinkButton()).padding(.top, 12)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.edge).padding(.top, Space.edge).padding(.bottom, 48)
        }
        .topBar(W.addDevice, shown: false)
        .animation(.ease, value: shows)
        .sensoryFeedback(.success, trigger: shows) { if case .came = $1 { true } else { false } }
        .task(id: turn) { await show() }
        .onDisappear(perform: withdraw)
    }

    private func about(_ title: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(title)
            if !words.isEmpty { Text(words).type(.body).foregroundStyle(.ink2) }
        }
    }

    /// None of the computers can be reached, so the page waits for one
    private var isAway: Bool {
        !phone.account.live && phone.computers.allSatisfy { $0.why == .off || $0.why == .offline || $0.state == .newer || $0.state == .older }
    }

    private func again() {
        withdraw()
        turn += 1
    }

    // One number, from when it is made until it is used, runs out, or its computer goes
    private func show() async {
        shows = .moment
        // For a computer that is on
        while !phone.account.live, !Task.isCancelled { await phone.bell.next() }
        guard !Task.isCancelled else { return }
        let its = phone.any
        by = its
        do {
            had = Set((try await phone.ask("device.list", nil, of: its))["devices"]?.list?.compactMap { $0["id"]?.string } ?? [])
            let made = try await phone.ask("device.invite", nil, of: its)
            guard let number = made["number"]?.string, let link = made["link"]?.string, let id = made["invitation"] else { throw Refused(code: "failed") }
            let (side, dark) = Link.squares(link)
            let one = Invitation(id: id, number: number, until: date(made["until"]?.string) ?? .now, side: side, dark: dark)
            guard !Task.isCancelled else { return withdraw(id) }
            shows = .number(one)
            await look(one, its)
        } catch {
            guard !Task.isCancelled else { return }
            let words = (error as? Refused)?.words ?? ""
            shows = .again(title: W.failed, words: words.isEmpty ? W.addNeeds : words)
        }
    }

    // The workspace says when one of the devices is another, and nobody that three wrong tries have used the number up: hence every few seconds
    private func look(_ made: Invitation, _ its: Computer) async {
        while (try? await Task.sleep(for: .seconds(min(3, max(0.1, made.until.timeIntervalSinceNow))))) != nil {
            if made.until <= .now { return over() }
            // The computer that made the number has to be there for it: once that is off, another one makes a new one
            if its.off, phone.account.live { return turn += 1 }
            guard let all = try? await phone.ask("device.list", nil, of: its), !Task.isCancelled else { continue }
            if let came = all["devices"]?.list?.first(where: { !had.contains($0["id"]?.string ?? "") }) { return shows = .came(name: came["name"]?.string ?? "") }
            if all["shown"]?["invitation"] == made.id, all["shown"]?["ended"]?["over"]?.truthy == true { return over() }
        }
    }
    private func over() { shows = .again(title: W.usedTitle, words: W.addOnce) }

    // Nobody comes in with a number that is no longer shown
    private func withdraw() {
        if case .number(let made) = shows { withdraw(made.id) }
    }
    private func withdraw(_ id: JSON) {
        guard let by, by.live else { return }
        Task { _ = try? await phone.ask("device.withdraw", ["invitation": id], of: by) }
    }
}

private extension JSON {
    var truthy: Bool {
        switch self {
        case .null, .bool(false): false
        default: true
        }
    }
}

/// The code that a camera reads, on white and with the room around it that a camera needs. Also in the dark, or it isn't read.
private struct Squares: View {
    let side: Int
    let dark: [Bool]

    var body: some View {
        Canvas { at, size in
            let one = size.width / CGFloat(max(side, 1))
            var path = Path()
            for (i, full) in dark.enumerated() where full { path.addRect(CGRect(x: CGFloat(i % side) * one, y: CGFloat(i / side) * one, width: one, height: one)) }
            at.fill(path, with: .color(.black), style: FillStyle(antialiased: false))
        }
        .frame(width: 152, height: 152).padding(Space.inside).background(.white, in: .rect(cornerRadius: Radius.picture, style: .continuous))
        .accessibilityElement().accessibilityLabel(W.addCode).accessibilityAddTraits(.isImage)
    }
}
