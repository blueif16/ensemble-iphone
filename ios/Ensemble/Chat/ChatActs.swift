import SwiftUI

/// What can be done with a chat, from its own page as from a list. Its name, its pin and the list come back from the computer when it has taken it.
@Observable final class ChatActs {
    /// The one that is getting another name
    fileprivate var renames: Chat?
    /// Counts what a computer didn't take
    private(set) var refused = 0

    /// Not on a phone that may only look, nor while its computer is away
    static func may(_ chat: Chat, _ phone: Phone) -> Bool { phone.account.may && phone.whose(chat.id).live }

    func pin(_ chat: Chat, _ phone: Phone) { ask("chat.pin", ["chat": .string(chat.id), "pinned": .bool(!chat.pinned)], phone) }
    func archive(_ chat: Chat, _ phone: Phone, then: @escaping () -> Void = {}) { ask("chat.archive", ["chat": .string(chat.id), "archived": true], phone, then: then) }
    fileprivate func rename(_ chat: Chat, _ title: String, _ phone: Phone) { ask("chat.rename", ["chat": .string(chat.id), "title": .string(title)], phone) }

    private func ask(_ what: String, _ with: JSON, _ phone: Phone, then: @escaping () -> Void = {}) {
        Task {
            do {
                try await phone.ask(what, with)
                then()
            } catch { refused += 1 }
        }
    }
}

/// The same as a menu's rows: `Menu { ChatMenu(chat: chat, acts: acts) } label: { … }`, `.contextMenu { … }`. `gone`: when it is in the archive
struct ChatMenu: View {
    let chat: Chat
    let acts: ChatActs
    var gone: () -> Void = {}
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    var body: some View {
        if let project = phone.projects.first(where: { $0.id == chat.project }) { Button("\(W.project): \(project.title)") { ways.go(.project(project.id)) } }
        Group {
            Button(W.rename) { acts.renames = chat }
            Button(chat.pinned ? W.unpin : W.pin) { acts.pin(chat, phone) }
            Button(W.archive) { acts.archive(chat, phone, then: gone) }
        }
        .disabled(!ChatActs.may(chat, phone))
    }
}

extension View {
    /// Once on the screen that has such menus: the sheet for the new name, and the touch that says that something wasn't taken
    func chatActs(_ acts: ChatActs) -> some View { modifier(Acted(acts: acts)) }
}

private struct Acted: ViewModifier {
    @Bindable var acts: ChatActs
    @Environment(Phone.self) private var phone
    func body(content: Content) -> some View {
        content.sheet(item: $acts.renames) { chat in NameSheet(name: chat.title) { acts.rename(chat, $0, phone) } }.sensoryFeedback(.error, trigger: acts.refused)
    }
}

private struct NameSheet: View {
    @State var name: String
    let save: (String) -> Void
    @FocusState private var writes: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let said = name.trimmingCharacters(in: .whitespacesAndNewlines)
        SheetPage(W.rename, fits: true) {
            TextField(W.rename, text: $name).textFieldStyle(.plain).type(.body).foregroundStyle(.ink).tint(.you).focused($writes).submitLabel(.done).onSubmit { done(said) }
                .padding(.horizontal, 20).frame(minHeight: 52).washed(in: .rect(cornerRadius: Radius.box, style: .continuous)).padding(.horizontal, Space.edge)
            Ends { Button(W.save) { done(said) }.buttonStyle(MainButton(wide: true)).disabled(said.isEmpty) }
        }
        .onAppear { writes = true }
    }

    private func done(_ said: String) {
        if !said.isEmpty { save(said) }
        dismiss()
    }
}
