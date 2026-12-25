import Observation
import SwiftUI

// The two ways in which something becomes something else. A picture grows into its page and goes back into the picture:
//   FramedPicture(chat: chat, path: path).grows(to: .step(chat: chat, step: step))   and   ways.go(.step(chat: chat, step: step), grows: true)
// An answer goes down into the pill that says what goes on, while the page under it comes back:
//   ways.sink(Falls(chat: chat, path: picture, from: frame))   where `frame` is the picture's own, `.frame(in: .global)`

/// The places' bar: whether it has drawn back while one reads on, and what falls into its pill
@Observable final class Dock {
    var mini = false
    /// How high the pill over the places is, with the letters and the words it has now; 0 while there is none
    var over: CGFloat = 0
    fileprivate(set) var falls: Falls?
    /// Where the pill is that says what goes on, on whatever page is in front; without a width while there is none
    @ObservationIgnored fileprivate var pill: CGRect?
}

/// The draft that was answered, on its way
nonisolated struct Falls: Hashable, Sendable {
    let chat: String
    let path: String?
    let from: CGRect
}

extension Ways {
    /// The page in front has been answered: it is gone at once, and its picture goes down into the pill
    func sink(_ what: Falls) {
        dock.falls = what
        // Its own way back, into the picture it came from, would be a second one
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { back() }
    }
}

extension View {
    /// This picture is where the page at `way` comes out of, when it is opened with `ways.go(way, grows: true)`
    func grows(to way: Way, radius: CGFloat = Radius.picture) -> some View { modifier(Grows(way: way, radius: radius)) }
    /// An answer falls into this: the pill that says what goes on
    func catches() -> some View { modifier(Catches()) }
    /// Over the whole app, once
    func falling() -> some View { modifier(Falling()) }
}

private struct Grows: ViewModifier {
    let way: Way
    let radius: CGFloat
    @Environment(\.growth) private var space
    func body(content: Content) -> some View {
        if let space {
            content.matchedTransitionSource(id: way, in: space) { $0.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)) }
        } else { content }
    }
}

private struct Catches: ViewModifier {
    @Environment(Ways.self) private var ways
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { ways.dock.pill = $0 }
    }
}

private struct Falling: ViewModifier {
    @Environment(Ways.self) private var ways
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.overlay { if let what = ways.dock.falls { Fall(what: what, to: ways.dock.pill, still: still) { ways.dock.falls = nil }.id(what) } }
    }
}

/// The table the draft lay on goes, its picture gets as small as the pill and is lost in it
private struct Fall: View {
    let what: Falls
    let to: CGRect?
    let still: Bool
    let ends: () -> Void
    @State private var down = false
    @State private var gone = false

    var body: some View {
        GeometryReader { room in
            let all = room.frame(in: .global)
            let pill = to.flatMap { $0.width > Size.pill ? $0 : nil } ?? CGRect(x: all.minX + Space.float, y: all.maxY - 150, width: all.width - 2 * Space.float, height: Size.pill)
            let at = down && !still ? pill : what.from
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) { Color.stage.frame(height: max(0, what.from.maxY - all.minY + 76)); Color.paper }.opacity(down ? 0 : 1)
                Picture(chat: what.chat, path: what.path).background(.stage).frame(width: at.width, height: at.height)
                    .clipShape(.rect(cornerRadius: down ? Size.pill / 2 : 0, style: .continuous))
                    .opacity(gone ? 0 : 1).offset(x: at.minX - all.minX, y: at.minY - all.minY)
            }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        .onAppear {
            withAnimation(.grow) { down = true } completion: { ends() }
            withAnimation(.linear(duration: 0.16).delay(still ? 0 : 0.34)) { gone = true }
        }
    }
}

extension EnvironmentValues {
    // By hand: `@Entry` is a macro that only Xcode has, and `ios/check.sh` goes without
    nonisolated private struct Growth: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
    /// In which pictures and pages find each other
    var growth: Namespace.ID? {
        get { self[Growth.self] }
        set { self[Growth.self] = newValue }
    }
    nonisolated private struct Edges: EnvironmentKey { static let defaultValue = EdgeInsets() }
    /// How much of the screen's edges the phone itself needs: the clock, the line at the bottom
    var edges: EdgeInsets {
        get { self[Edges.self] }
        set { self[Edges.self] = newValue }
    }
}

nonisolated extension EdgeInsets {
    /// As what is laid out may go by them. A page's sums come out at 34.00000000000006 for an edge of 34, and a little differently each time: that would be
    /// taken for a keyboard, and what keeps its distance by it would move the sum again and be laid out without end.
    var even: EdgeInsets {
        let its = [top, leading, bottom, trailing].map { ($0 * 100).rounded() / 100 }
        return EdgeInsets(top: its[0], leading: its[1], bottom: its[2], trailing: its[3])
    }
    /// Whether a keyboard takes the room at the bottom, over the phone's `own` edge
    func hasKeyboard(over own: EdgeInsets) -> Bool { bottom > own.bottom }
}
