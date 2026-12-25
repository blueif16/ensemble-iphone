import SwiftUI

/// Speaking over a film on the whole screen: the button under the right thumb, and the words as a line at the picture's foot, like a subtitle. The page
/// gives it the distance from the screen's edges.
struct SaidOnFilm: View {
    let saying: Saying
    let hold: String

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear.allowsHitTesting(false)
            if let now = saying.now { line(now).transition(.opacity) }
            SayTip(saying: saying, hold: hold, colour: .white, side: .trailing).shadow(color: .black.opacity(0.7), radius: 4)
                .frame(width: 210, alignment: .trailing).padding(.trailing, -4).padding(.bottom, 92).allowsHitTesting(false)
            if saying.stays { SayCancel(saying: saying).padding(.trailing, 88).padding(.bottom, 10).transition(.opacity) }
            SayButton(saying, .film)
        }
        .animation(.ease, value: saying.now == nil).animation(.ease, value: saying.stays)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1) // the film stays to be seen
    }

    private func line(_ now: Saying.Hold) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.beside) {
            if let at = now.goes.at { Text(at).type(.strong).monospacedDigit().foregroundStyle(.youInk) }
            SaidWords(now: now, ink: .white, soft: .white.opacity(0.72)).type(.body).lineLimit(4).truncationMode(.head).opacity(saying.slips ? 0.5 : 1)
        }
        .padding(.horizontal, 18).padding(.vertical, 10).background(.overPicture, in: .rect(cornerRadius: Radius.picture, style: .continuous))
        .frame(maxWidth: 540)
        // Between the button and as much on the other side
        .padding(.horizontal, saying.stays ? 160 : 88).padding(.bottom, 4).frame(maxWidth: .infinity).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The way out of what goes on without a finger
struct SayCancel: View {
    let saying: Saying
    var body: some View { Button(W.cancel) { saying.drop() }.buttonStyle(LinkButton()) }
}

/// On the strip of a film: from where the note will stand to where the film is now. The bead is where the note's own is a moment later
struct SayTail: View {
    let saying: Saying
    let film: FilmPlayer

    var body: some View {
        if let from = saying.now?.goes.second, film.total > 0 {
            GeometryReader { its in
                let start = min(1, from / film.total) * its.size.width, end = min(1, film.time / film.total) * its.size.width
                ZStack(alignment: .bottomLeading) {
                    Color.clear
                    Capsule().fill(.you).frame(width: max(0, end - start), height: 4).background { Capsule().inset(by: -2).fill(.stage) }.offset(x: start)
                    StripDot(at: start)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
