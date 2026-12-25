import SwiftUI

/// A document the agent wrote, to be read. It has no scrolling of its own. `ontap`: a tap on a passage begins a note on it, with its line and its first
/// words. The notes stand under what they are about, and `onnote` opens one.
struct TextPage: View {
    let chat, path: String
    /// On this version of it
    var notes: [Note] = []
    /// The line of the passage that is being written about
    var at: Int?
    /// Takes the title that the document begins with, for a page that is headed by it. Here it isn't said again
    var title: Binding<String?>?
    /// It is read, and is this file: its SHA-256
    var came: (String?) -> Void = { _ in }
    var onnote: (Note) -> Void = { _ in }
    var ontap: ((Int, String) -> Void)?
    @Environment(Phone.self) private var phone
    @State private var rows: [Row]?
    @State private var why: String?

    nonisolated private struct Row: Identifiable, Sendable {
        let id: Int
        let passage: Passage
        let words: String
    }

    var body: some View {
        let all = rows ?? [], under = Dictionary(grouping: notes) { StepDesk.line($0.place) ?? 0 }
        LazyVStack(alignment: .leading, spacing: 4) {
            if rows == nil { Text(why ?? W.oneMoment).type(.text).foregroundStyle(.ink3).padding(.vertical, 8) }
            ForEach(all) { row in
                VStack(alignment: .leading, spacing: 0) {
                    passage(row)
                    said(under[row.id] ?? [])
                }
            }
            // Of a line that isn't there, or not yet
            said(notes.filter { note in !all.contains { $0.id == StepDesk.line(note.place) } })
        }
        .foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.edge).padding(.bottom, Space.float)
        .leaves()
        .task(id: "\(chat)|\(path)") { await read() }
    }

    @ViewBuilder private func passage(_ row: Row) -> some View {
        // Its ground is wider than its words, which stand where all words do
        let its = PassageView(passage: row.passage, chat: chat).equatable().padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: Size.touch, alignment: .leading)
            .background { RoundedRectangle(cornerRadius: Space.inside, style: .continuous).fill(row.id == at ? Color.wash : .clear).padding(.horizontal, -Space.beside).animation(.ease, value: at) }
        if let ontap {
            its.contentShape(.rect).onTapGesture { ontap(row.id, row.words) }.accessibilityAddTraits(.isButton).accessibilityAction { ontap(row.id, row.words) }
        } else { its.textSelection(.enabled) }
    }

    private func said(_ notes: [Note]) -> some View {
        ForEach(notes) { note in
            Button { onnote(note) } label: {
                Text(verbatim: note.words).type(.body).foregroundStyle(.youInk).multilineTextAlignment(.leading)
                    .padding(.top, 4).padding(.bottom, 10).frame(maxWidth: .infinity, minHeight: Size.touch, alignment: .topLeading).contentShape(.rect)
            }
            .buttonStyle(CardButton())
        }
    }

    // While its computer is away it says so, and it is read as soon as that is back
    private func read() async {
        (rows, why) = (nil, nil)
        // Without the place in it, but a name may have a # too
        let path = path.replacing(/#[^#.\/]*$/, with: "")
        while !Task.isCancelled {
            do {
                let its = try await phone.files.text(chat, path)
                var all = await Self.rows(its.words)
                if let title {
                    if case .head(1, _)? = all.first?.passage { title.wrappedValue = all.removeFirst().passage.words } else { title.wrappedValue = nil }
                }
                rows = all
                came(its.version)
                return
            } catch {
                let code = (error as? Refused)?.code
                why = phone.files.whyNot(error, chat, offline: W.textNeedsConnection, or: W.textNotRead)
                guard code != "damaged", !phone.whose(chat).live || code == "away" || code == "lost" else { return }
                await phone.files.whenThere(chat, path)
                try? await Task.sleep(for: .milliseconds(300)) // one that breaks off again and again isn't asked for in one breath
                why = nil
            }
        }
    }

    @concurrent private nonisolated static func rows(_ text: String) async -> [Row] {
        var blocks = Blocks()
        blocks.take(text)
        return zip(blocks.all, Reading.passages(blocks.all, own: Texts.own, most: 5 * Limit.long)).map { block, passage in
            Row(id: block.from + 1, passage: passage, words: String(passage.words.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(60)))
        }
    }
}

nonisolated extension Passage {
    /// Its words without their marks
    var words: String {
        switch self {
        case .head(_, let its), .p(let its): its.words
        case .code(let text), .plain(let text): text
        case .rule: ""
        case .quote(let parts): parts.map(\.words).joined(separator: " ")
        case .list(let list): list.words
        case .table(let rows): rows.joined().map(\.words).joined(separator: " ")
        }
    }
}
nonisolated private extension Listed {
    var words: String {
        items.flatMap(\.parts).map { part in
            switch part {
            case .words(let its), .more(let its): its.words
            case .list(let inner): inner.words
            }
        }.joined(separator: " ")
    }
}
nonisolated extension [Inline] {
    /// What stands there, without the marks
    var words: String {
        map { one in
            switch one {
            case .text(let t), .code(let t), .name(let t), .link(_, let t, _), .picture(_, let t): t
            case .strong(let its), .em(let its), .struck(let its): its.words
            case .newLine: "\n"
            }
        }.joined()
    }
}
