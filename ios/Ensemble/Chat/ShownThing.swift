import SwiftUI

/// What an agent shows in the middle of a chat: a film, pictures, a text or a page to open, or where it can be seen. The lazy list of the chat makes it
/// when it comes near, and only then is anything asked for. `opensStep`: a film that is the newest draft of a step opens there, with all that can be
/// done with it
struct ShownThing: View {
    let shown: Shown
    let chat: String
    var opensStep = false
    @Environment(Phone.self) private var phone
    @Environment(\.openURL) private var open
    @State private var opens = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch shown.look {
            case .film: ShownFilm(shown: shown, chat: chat, opensStep: opensStep); note
            case .pictures(let paths): Album(chat: chat, paths: paths); note
            case .text: row(.page) { opens = true }
            case .page(let url, false): row(.web) { open(Leaves.asked(url)) }.accessibilityAddTraits(.isLink)
            case .page: row(.web) { opens = true }
            case .other: row(.picture) { opens = true }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $opens) {
            if shown.look == .text { SheetPage(words.title) { TextPage(chat: chat, path: shown.show) } } else {
                SheetPage(words.title, fits: true) { Text(words.line).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge) }
            }
        }
    }

    private var words: (title: String, line: String) { shown.row(phone.whose(chat).called) }

    @ViewBuilder private var note: some View {
        if let note = shown.note, !note.isEmpty { Text(note).type(.small).foregroundStyle(.ink2) }
    }

    private func row(_ icon: AppIcon.Name, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(alignment: .leading, spacing: 8) {
                if let path = shown.picture, !path.isEmpty { FramedPicture(chat: chat, path: path) }
                HStack(spacing: Space.beside) {
                    FixedIcon(icon).foregroundStyle(.ink3)
                    Text(words.title).type(.body).underline(color: .rule).foregroundStyle(.ink).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, minHeight: Size.touch, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(CardButton())
    }
}

/// A film stands as its picture, with the second it is about. It grows into its step's page, or into the whole screen, where it plays
private struct ShownFilm: View {
    let shown: Shown
    let chat: String
    let opensStep: Bool
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @State private var film: FilmPlayer?
    @State private var full = false
    @Namespace private var space

    var body: some View {
        let (path, from) = FilmPlayer.parts(shown.show), seconds = from > 0 ? from : shown.seconds
        let poster = shown.picture ?? "\(path)#t=\(from)", face = FramedPicture(chat: chat, path: poster, film: true, seconds: seconds)
        Group {
            if let step = step(path) {
                let way = Way.step(chat: chat, step: step)
                Button { ways.go(way, grows: true) } label: { face.grows(to: way) }
            } else {
                Button { plays(poster) } label: { face }
                    .matchedTransitionSource(id: "film", in: space) { $0.clipShape(RoundedRectangle(cornerRadius: Radius.picture, style: .continuous)) }
                    .cover($full, from: "film", in: space) { if let film { FilmFull(film: film, poster: poster) { full = false }.onDisappear { if full { film.rest() } } } }
                    .onChange(of: full) { if !full { film?.rest() } }
            }
        }
        .buttonStyle(CardButton()).accessibilityLabel(seconds.map { "\(W.play), \(W.clock($0, tenths: false))" } ?? W.play)
    }

    private func step(_ path: String) -> String? {
        guard opensStep else { return nil }
        return phone.chat(chat).workflow?.steps.flat.last { $0.round?.show.map { FilmPlayer.parts($0).path } == path }?.id
    }

    private func plays(_ poster: String) {
        let its = film ?? FilmPlayer(phone, chat: chat, path: shown.show, seconds: shown.seconds)
        (film, full) = (its, true)
        Task { await its.play() }
    }
}
