import SwiftUI

/// Every chat, the pinned ones first, then under the day on which something last happened in it. What goes on in one stands under its name. The system's
/// list, for its swipes: to the right pins, to the left archives; a long press has the same and more.
struct ChatsScreen: View {
    @Environment(Phone.self) private var phone
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var words = ""
    @State private var acts = ChatActs()

    var body: some View {
        List {
            PageHead(W.chats).asRow()
            if !phone.chats.isEmpty { SearchField(W.searchChats, text: $words).padding(.horizontal, Space.float).padding(.top, 16).asRow() }
            if phone.known.contains(.chats) {
                let all = lines
                if all.isEmpty { Nothing(phone.chats.isEmpty ? W.noChats : W.nothingFound).asRow() }
                ForEach(all) { line in
                    // One view for each line, so that the list knows their number without making them
                    ZStack {
                        switch line {
                        case .head(let words): GroupHead(words)
                        case .waits(let entry): WaitsRow(entry: entry)
                        case .chat(let chat): ChatRow(chat: chat).contextMenu { ChatMenu(chat: chat, acts: acts) }
                        }
                    }
                    .swipeActions(edge: .leading) { if case .chat(let chat) = line, ChatActs.may(chat, phone) { Aside(chat.pinned ? W.unpin : W.pin) { acts.pin(chat, phone) } } }
                    .swipeActions(edge: .trailing) { if case .chat(let chat) = line, ChatActs.may(chat, phone) { Aside(W.archive) { acts.archive(chat, phone) } } }
                    .asRow()
                }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(.paper).scrollDismissesKeyboard(.immediately).scrolledByHand()
        .animation(still ? nil : .settle, value: phone.chats.map(\.id)).animation(still ? nil : .settle, value: phone.chats.filter(\.pinned).map(\.id))
        .chatActs(acts)
        .root()
        .watching(.chats)
        .unseen(unless: phone.known.contains(.chats))
    }

    private var lines: [ChatsLine] {
        _ = scene // the app may be opened again on another day
        let asked = phone.chats.isEmpty ? "" : words.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hits = asked.isEmpty ? phone.chats : named(asked), pinned = hits.filter(\.pinned)
        // What begins a chat has no other place while it waits to go out; nor has what waited for a computer that isn't one of the person's any more
        var all: [ChatsLine] = asked.isEmpty ? phone.outbox.list.filter { $0.what == "chat.new" || $0.what == "workflow.run" || phone.outbox.left($0) }.map(ChatsLine.waits) : []
        if !pinned.isEmpty { all += [.head(W.pinned)] + pinned.map(ChatsLine.chat) }
        // They come the newest first: a day is asked for once, and holds until one is older
        var from = Date.distantFuture
        for chat in hits where !chat.pinned {
            if let at = date(chat.last), at < from {
                let day = W.dayOver(at)
                all.append(.head(day.words))
                from = day.from
            }
            all.append(.chat(chat))
        }
        return all
    }

    // By its own name or its project's
    private func named(_ asked: String) -> [Chat] {
        let names = Dictionary(phone.projects.map { ($0.id, $0.title) }) { a, _ in a }
        return phone.chats.filter { "\($0.title) \($0.project.flatMap { names[$0] } ?? "")".lowercased().contains(asked) }
    }
}

nonisolated private enum ChatsLine: Identifiable {
    case head(String), waits(Entry), chat(Chat)
    var id: String {
        switch self {
        case .head(let words): words
        case .waits(let entry): entry.id
        case .chat(let chat): chat.id
        }
    }
}

private extension View {
    /// A line of the system's list that looks like a page's: from edge to edge, in the page's column, without a rule
    func asRow() -> some View {
        frame(maxWidth: Size.column).frame(maxWidth: .infinity).listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.paper)
    }
}

/// What a row that is pushed aside does. The system writes it in white, on a colour that says nothing: neither is anybody's turn, and nothing is lost.
private struct Aside: View {
    let words: String
    let act: () -> Void
    @Environment(\.colorScheme) private var scheme
    init(_ words: String, act: @escaping () -> Void) { (self.words, self.act) = (words, act) }
    var body: some View { Button(words, action: act).tint(scheme == .dark ? Color.washDeep : .ink2) }
}

/// A chat in a list: its agent, with how far its workflow is, and what goes on in it. `placed`: also on which computer, where there are several
struct ChatRow: View {
    let chat: Chat
    var placed = true
    @Environment(Ways.self) private var ways

    var body: some View {
        // What is done says so by its ring alone
        let stands = chat.stands.flatMap { $0.tone == .over ? nil : $0 }
        Button { ways.go(.chat(chat.id)) } label: {
            ListRow(chat.title, stands?.title, in: chat.state == .stopped ? .fail : stands?.tone.ink ?? .ink2, at: placed ? chat.id : nil, lead: { AgentRing(chat) })
        }
        .buttonStyle(RowButton())
    }
}

/// What waits to go out, over the chats
private struct WaitsRow: View {
    let entry: Entry
    @Environment(Phone.self) private var phone

    var body: some View {
        ListRow(entry.wrote, phone.outbox.says(entry), in: phone.outbox.isBad(entry) ? .fail : .ink2, lines: 3) {
            FixedIcon(entry.what == "workflow.run" ? .flow : .chat).foregroundStyle(.ink3).frame(width: Size.ring, height: Size.ring)
        } tail: {
            Button(W.remove) { phone.outbox.drop(entry.id) }.buttonStyle(LinkButton()).onceRead(entry.id)
        }
    }
}

extension Outbox {
    /// It doesn't go out by itself any more
    func isBad(_ entry: Entry) -> Bool { left(entry) || entry.error != nil }
    /// How it stands with what the person wrote: on its way, waiting for its computer, or refused with the reason
    func says(_ entry: Entry) -> String {
        if left(entry) { return W.notYours(entry.to.name) }
        let its = whose(entry)
        if let error = entry.error { return error.words.isEmpty ? W.notTaken(its.called) : error.words }
        // Its files go up also while the computer is off
        if let phone, phone.account.reached, let share = phone.parcels.share(of: entry.files) { return phone.parcels.isUsedUp ? W.usedUp : W.goesUp(share) }
        return its.live ? W.sending : W.waitsToSend(its.called)
    }
    /// It hasn't left this phone, and isn't about to. Once it was sent it may have arrived, and can't be taken back
    func isHere(_ entry: Entry) -> Bool { entry.went != true && (!whose(entry).live || phone?.parcels.share(of: entry.files) != nil) }
}

extension Entry {
    /// What the person wrote or pressed, that waits to go out (parts.js)
    var wrote: String {
        if let words = with["words"]?.string, !words.isEmpty { return words }
        if let said, !said.isEmpty { return said }
        if let notes = with["notes"]?.list { return W.n(notes.count, "note") }
        return "\(W.approve): \(about ?? "")"
    }
}
