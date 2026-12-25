import SwiftUI

/// The way through a film by thumb: its pictures beside each other, a head where it stands, and a dot at each note. The whole strip answers, and a finger
/// that lands near a note goes to its second and opens it.
struct FilmStrip: View {
    let film: FilmPlayer
    var pins: [Pin] = []
    var onpin: (Pin) -> Void = { _ in }
    /// The person has gone to another second
    var onmove: () -> Void = {}
    @State private var drag: Drag?
    @State private var width: CGFloat = 0

    private struct Drag { var pin: Pin?, ran: Bool }

    var body: some View {
        ZStack { if width > 0 { FilmFrames(chat: film.chat, path: film.path, total: film.total, count: max(1, Int((width / 60).rounded()))) } }
            .asStrip()
            .overlay(alignment: .bottomLeading) { ForEach(pins.filter { $0.at != nil && $0.n != nil }) { StripDot(at: x($0)) } }
            .overlay { FilmHead(film: film, width: width, onmove: onmove) }
            .contentShape(Rectangle().inset(by: -6))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // Before the page's own gestures: a finger that goes to the right here doesn't close it
            .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { moved($0.location.x) }.onEnded { _ in ended() })
            .sensoryFeedback(.selection, trigger: drag?.pin?.id) { _, now in now != nil }
    }

    private func x(_ pin: Pin) -> CGFloat { film.total > 0 ? (pin.at ?? 0) / film.total * width : 0 }
    private func second(_ x: CGFloat) -> Double { width > 0 ? max(0, min(1, x / width)) * film.total : 0 }

    private func moved(_ to: CGFloat) {
        guard film.total > 0 else { return }
        if drag == nil {
            let pin = pins.first { $0.at != nil && $0.n != nil && abs(x($0) - to) < 14 }
            drag = Drag(pin: pin, ran: film.plays || film.waits)
            film.pause()
            film.hold(true)
            film.look(at: pin?.at ?? second(to))
            return onmove()
        }
        if let pin = drag?.pin, abs(x(pin) - to) < 8 { return }
        drag?.pin = nil
        film.look(at: second(to))
        onmove()
    }

    private func ended() {
        guard let its = drag else { return }
        drag = nil
        film.hold(false)
        if let pin = its.pin { onpin(pin) } else if its.ran { Task { await film.play() } }
    }
}

/// Pictures out of the film, each from the middle of its part. They are asked for once, small, and stay on the phone as every picture does.
private struct FilmFrames: View {
    let chat, path: String
    let total: Double
    let count: Int

    var body: some View {
        HStack(spacing: 0) { ForEach(0..<count, id: \.self) { i in Picture(chat: chat, path: total > 0 ? "\(path)#t=\(second(i))" : nil) } }
    }
    private func second(_ i: Int) -> String { JSON.number(((Double(i) + 0.5) / Double(count) * total * 10).rounded() / 10).text }
}

/// Where the film stands. It alone is drawn anew while the film runs
private struct FilmHead: View {
    let film: FilmPlayer
    let width: CGFloat
    let onmove: () -> Void

    var body: some View {
        let at = film.total > 0 ? min(1, film.time / film.total) * width : 0
        ZStack(alignment: .leading) {
            Color.clear
            RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 4, height: 58).background { RoundedRectangle(cornerRadius: 3).inset(by: -1).fill(.overPicture) }.offset(x: at - 2)
        }
        .frame(height: Strips.high).allowsHitTesting(false)
        .accessibilityElement().accessibilityLabel(W.where).accessibilityValue("\(film.clock) \(W.of(W.clock(film.total, tenths: false)))")
        .accessibilityAdjustableAction { film.seek(film.time + ($0 == .increment ? 1 : -1)); onmove() }
    }
}

/// The second where it stands, how long it is, and its sound
struct FilmTime: View {
    let film: FilmPlayer

    var body: some View {
        HStack(spacing: 0) {
            Text("\(Text(film.clock).monospacedDigit()) \(film.total > 0 ? W.of(W.clock(film.total, tenths: false)) : "")").type(.body).lineLimit(1).barLetters().accessibilityHidden(true)
            Spacer(minLength: Space.card)
            Button(action: film.mute) { FixedIcon(film.muted ? .mute : .loud).frame(width: Size.touch, height: Size.touch).contentShape(.circle) }
                .buttonStyle(CardButton()).accessibilityLabel(film.muted ? W.sound : W.mute)
        }
        .foregroundStyle(.white).padding(.top, 6).padding(.leading, 20).padding(.trailing, 8)
    }
}

/// What the strips of a film and of pictures have in common
nonisolated enum Strips {
    static let high: CGFloat = 48
    /// How far the paper is under the picture, with the line of words that stands under a strip of its film or of all pictures
    static let film: CGFloat = 116, pictures: CGFloat = 96
}

extension View {
    /// A film's pictures, or all pictures, beside each other
    func asStrip() -> some View {
        frame(maxWidth: .infinity).frame(height: Strips.high).background(.white.opacity(0.14)).clipShape(.rect(cornerRadius: Radius.thumb, style: .continuous)).accessibilityHidden(true)
    }
}

/// Where a note is
struct StripDot: View {
    let at: CGFloat
    var body: some View {
        Circle().fill(.you).frame(width: 10, height: 10).background { Circle().inset(by: -2).fill(.stage) }.offset(x: at - 5, y: 3).accessibilityHidden(true)
    }
}
