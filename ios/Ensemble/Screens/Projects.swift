import SwiftUI

// The computers' projects by their names, and one of them: its chats, then its files as the computer lists them, a folder at a time. A file opens over
// the project as a chat's files do.

struct ProjectsScreen: View {
    @Environment(Phone.self) private var phone

    var body: some View {
        Paper(lazy: true) {
            PageHead(W.projects).padding(.bottom, 12)
            if phone.known.contains(.chats) {
                if phone.projects.isEmpty { Nothing(W.noProjects) }
                ForEach(phone.projects) { ProjectRow(project: $0) }
            }
        }
        .root()
        .watching(.chats, .projects)
        .unseen(unless: phone.known.contains(.chats))
    }
}

private struct ProjectRow: View {
    let project: Project
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.dynamicTypeSize) private var text

    var body: some View {
        let chats = phone.chats(in: project.id)
        // With the largest letters the picture goes under the words
        let beside = text.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.card)) : AnyLayout(HStackLayout(spacing: 16))
        Button { ways.go(.project(project.id)) } label: {
            beside {
                VStack(alignment: .leading, spacing: 1) {
                    Text(project.title).type(.title).foregroundStyle(.ink).lineLimit(text.lines(2))
                    SaysWhere(chats.isEmpty ? W.noChats : W.chatsIn(chats.count), in: .ink2, at: project.id).type(.small)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                if let made = chats.made { Thumb(chat: made.chat, path: made.path) }
            }
            .padding(.horizontal, Space.edge).padding(.vertical, 12).frame(minHeight: 80).accessibilityElement(children: .combine)
        }
        .buttonStyle(RowButton())
    }
}

private extension [Chat] {
    /// The newest picture that a workflow in them made, and the chat it is opened through
    var made: (chat: String, path: String)? {
        lazy.compactMap { chat in chat.workflow?.steps.flat.last { $0.picture?.isEmpty == false }?.picture.map { (chat: chat.id, path: $0) } }.first
    }
}

/// One project. `at`: a folder in it, with `/`, which is a page of its own with what lies in it
struct ProjectScreen: View {
    let id: String
    let at: String
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @State private var opened: ProjectFile?

    init(id: String, at: String? = nil) { (self.id, self.at) = (id, (at ?? "").split(separator: "/").joined(separator: "/")) }

    var body: some View {
        let its = phone.whose(id), project = phone.projects.first { $0.id == id }, chats = phone.chats(in: id), folder = at.split(separator: "/").last.map(String.init)
        Paper(lazy: true) {
            if let project {
                VStack(alignment: .leading, spacing: 4) {
                    if folder == nil, let made = chats.made { FramedPicture(chat: made.chat, path: made.path).padding(.bottom, 12).accessibilityHidden(true) }
                    Heading(folder ?? project.title)
                    if folder == nil { There(id) }
                }
                .padding(.horizontal, Space.edge).padding(.top, 24).padding(.bottom, 12)
                if folder == nil {
                    ForEach(chats) { ChatRow(chat: $0, placed: false) }
                    if chats.isEmpty { Text(phone.account.may ? W.emptyChat : W.noChats).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge) }
                }
                ProjectFiles(project: id, at: at, opened: $opened)
            }
        }
        .topBar(project?.title ?? "", shown: folder != nil)
        .foot {
            if phone.account.may, project != nil { Button { ways.go(.new(project: id)) } label: { Named(W.newChat, .pen) }.buttonStyle(GlassButton()) }
        }
        .watching(.chats, .files, .projects)
        .onChange(of: chats.map(\.id), initial: true) { phone.about($1) }
        .unseen(unless: phone.known.contains(folder == nil ? .chats : .files), of: its)
        // Its files are opened through a chat in it
        .sheet(item: $opened) { FileSheet(file: $0, chat: chats.first?.id) }
    }

    /// A folder's own entries, each by name: the folders in it, then its files
    static func here(_ files: [ProjectFile], _ at: String) -> (folders: [String], files: [ProjectFile]) {
        let here = at.isEmpty ? "" : at + "/", from = here.count
        var folders: Set<String> = []
        var own: [ProjectFile] = []
        for f in files where f.rel.hasPrefix(here) {
            let rest = f.rel.dropFirst(from)
            if let cut = rest.firstIndex(of: "/") { folders.insert(String(rest[..<cut])) } else { own.append(f) }
        }
        return (folders.sorted { $0.localizedCompare($1) == .orderedAscending }, own.sorted { $0.rel.localizedCompare($1.rel) == .orderedAscending })
    }
}

// A view of its own: a computer may have thousands of files, which are gone through again only when they change, and not with every word of a chat
private struct ProjectFiles: View {
    let project: String
    let at: String
    @Binding var opened: ProjectFile?
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    var body: some View {
        let files = phone.files(in: project)
        let (folders, own) = ProjectScreen.here(files ?? [], at)
        if !folders.isEmpty || !own.isEmpty {
            if at.isEmpty { GroupHead(W.files) }
            ForEach(folders, id: \.self) { name in row(.folder, name) { ways.go(.project(project, files: at.isEmpty ? name : "\(at)/\(name)")) } }
            ForEach(own) { file in row(Kinds.isPicture(file.path) ? .picture : Kinds.isFilm(file.path) ? .film : .page, file.name) { opened = file } }
        } else if !at.isEmpty, files != nil || phone.whose(project).live { Nothing(files == nil ? W.oneMoment : W.noFiles) }
    }

    private func row(_ icon: AppIcon.Name, _ name: String, act: @escaping () -> Void) -> some View {
        Button(action: act) { ListRow(name, lead: { FixedIcon(icon).foregroundStyle(.ink3).frame(width: Size.ring, height: Size.ring) }) }.buttonStyle(RowButton())
    }
}

extension ProjectFile {
    var name: String { rel.split(separator: "/").last.map(String.init) ?? rel }
}

// A text is read in the sheet itself; a picture or a film stands there as a chat shows it
private struct FileSheet: View {
    let file: ProjectFile
    let chat: String?
    @Environment(Phone.self) private var phone

    var body: some View {
        let path = Far.bare(file.path), isText = Kinds.isText(path)
        SheetPage(file.name) {
            if !isText, !Kinds.isFilm(path), !Kinds.isPicture(path) { says(W.notHere(phone.whose(file.path).called)) } else if let chat {
                if isText { TextPage(chat: chat, path: path) } else { ShownThing(shown: Shown(id: path, show: path), chat: chat).padding(.horizontal, Space.edge) }
            } else { says(W.noChatToOpen) }
        }
    }

    private func says(_ words: String) -> some View { Text(words).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge) }
}
