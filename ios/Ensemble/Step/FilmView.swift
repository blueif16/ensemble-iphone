import SwiftUI

/// A film's picture with the button that plays it. A tap plays it and stops it; `marks`: a tap says where a note belongs instead, and `hint` how.
struct FilmStage: View {
    let film: FilmPlayer
    let poster: String?
    let most: CGFloat
    var marks = false
    var pins: [Pin] = []
    var hint: String?
    /// It is drawn on the whole screen: a player has one picture
    var elsewhere = false
    /// The person speaks, and looks at the picture meanwhile
    var speaks = false
    var onspot: (CGPoint) -> Void = { _ in }
    @State private var still: CGSize?

    var body: some View {
        let shape = Shapes.ratio(film.size ?? still ?? Shapes.of(film.chat, poster))
        StageRoom(shape: shape, most: most) {
            ZStack {
                Color.black.onTapGesture { if !marks { film.toggle() } }
                ZStack {
                    if film.isOpen, !elsewhere { FilmLayer(player: film.player) }
                    if !film.began { Picture(chat: film.chat, path: poster, fills: false) { if let size = $0, let poster { Shapes.known(film.chat, poster, size); still = size } } }
                    if !pins.isEmpty, !film.plays { FilmSpots(film: film, pins: pins) }
                }
                .contentShape(.rect)
                .onTouch { at, size in if marks { onspot(CGPoint(x: at.x / size.width * 100, y: at.y / size.height * 100)) } else { film.toggle() } }
                .aspectRatio(shape, contentMode: .fit)
                BigPlay(film: film, away: marks || speaks)
            }
            .overlay(alignment: .bottom) { if let words = film.says ?? hint { OnPicture(words: words).allowsHitTesting(false) } }
        }
        .clipped()
        .accessibilityElement().accessibilityLabel(film.plays ? W.pause : W.play).accessibilityValue(film.says ?? "").accessibilityAddTraits(.isButton).accessibilityAction { film.toggle() }
    }
}

// Those at the second where the film stands
private struct FilmSpots: View {
    let film: FilmPlayer
    let pins: [Pin]
    var body: some View { Spots(pins: pins.filter { abs(($0.at ?? 0) - film.time) <= 0.15 }) }
}

/// It goes while the film runs and while a note is written or said
private struct BigPlay: View {
    let film: FilmPlayer
    let away: Bool

    var body: some View {
        // Waiting in the middle of playing: only the ring, since it plays on by itself
        let shows = !away && (film.waits || !film.plays)
        FixedIcon(.play, 32).foregroundStyle(.white).opacity(film.waits && film.began ? 0 : 1).frame(width: 68, height: 68)
            .floats(in: .circle, tint: Color.overPicture.opacity(0.7))
            .overlay { if film.waits { Ring().padding(-5) } }
            .opacity(shows ? 1 : 0).animation(.ease, value: shows).allowsHitTesting(false)
    }
}

/// Turns while something is on its way
private struct Ring: View {
    @State private var turns = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Circle().trim(from: 0, to: 0.25).stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(turns ? 360 : 0))
            .onAppear { if !still { withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { turns = true } } }
    }
}

/// The film alone on the whole screen, lying on its side while the phone is held upright. A tap plays it and stops it, and while it stands still one can
/// go through it.
struct FilmFull: View {
    let film: FilmPlayer
    let poster: String?
    /// The draft it is of, where the person can say notes on it
    var desk: StepDesk?
    let close: () -> Void
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let turned = width == .compact && height == .regular && Shapes.ratio(film.size ?? Shapes.of(film.chat, poster)) > 1
        GeometryReader { room in
            let edges = room.safeAreaInsets
            let all = CGSize(width: room.size.width + edges.leading + edges.trailing, height: room.size.height + edges.top + edges.bottom)
            ZStack {
                Color.black.onTapGesture(perform: film.toggle)
                FilmStage(film: film, poster: poster, most: .infinity, speaks: speaks)
                over.padding(.vertical, 20).padding(.horizontal, turned ? 28 : max(20, edges.leading, edges.trailing))
                if let desk, desk.takesVoice {
                    SaidOnFilm(saying: desk.saying, hold: desk.saysHow).padding(.vertical, 24).padding(.horizontal, turned ? 28 : max(28, edges.leading, edges.trailing))
                }
            }
            .frame(width: turned ? all.height : all.width, height: turned ? all.width : all.height).rotationEffect(.degrees(turned ? 90 : 0))
            .position(x: all.width / 2 - edges.leading, y: all.height / 2 - edges.top)
        }
        .background(.black).environment(\.colorScheme, .dark).withoutClock()
        .accessibilityAction(.escape, close)
        .speaks(desk?.saying, hold: desk?.saysHow ?? "") {
            close()
            desk?.begin()
        }
    }

    private var speaks: Bool { desk?.saying.now != nil }

    private var over: some View {
        VStack(spacing: 0) {
            WhiteButton(.close, W.close, act: close).floats(in: .circle, tint: .onDark, answers: true).frame(maxWidth: .infinity, alignment: .trailing)
            Spacer(minLength: 0)
            if !film.plays, !speaks {
                VStack(spacing: 0) { FilmStrip(film: film).padding([.horizontal, .top], 12); FilmTime(film: film) }
                    .background(.overPicture, in: .rect(cornerRadius: Radius.picture, style: .continuous)).frame(maxWidth: Size.column).padding(.trailing, desk?.takesVoice == true ? 76 : 0).transition(.opacity)
            }
        }
        .animation(.ease, value: film.plays).animation(.ease, value: speaks)
    }
}
