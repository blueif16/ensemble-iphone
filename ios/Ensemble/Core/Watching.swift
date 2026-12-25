import SwiftUI

/// A list that every computer has. The last two are asked for once at each connection (lists.js), the others say every change.
nonisolated enum Watched: String, Sendable, CaseIterable { case inbox, chats, machine, files, asks, projects, workflows }

extension View {
    /// Keeps these lists up to date while the view is on the screen.
    func watching(_ what: Watched...) -> some View { modifier(Watching(lists: what)) }
    /// Keeps the chat up to date while the view is on the screen.
    func watching(chat id: String) -> some View { modifier(Watching(chat: id)) }
}

private struct Watching: ViewModifier {
    var lists: [Watched] = []
    var chat: String?
    @Environment(Phone.self) private var phone

    func body(content: Content) -> some View {
        content
            .onAppear {
                lists.forEach(phone.watch)
                if let chat { phone.watch(chat: chat) }
            }
            .onDisappear {
                lists.forEach(phone.unwatch)
                if let chat { phone.unwatch(chat: chat) }
            }
    }
}
