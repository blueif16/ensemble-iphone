import SwiftUI

/// The button one speaks with, wherever it stands: `SayButton(saying, .box)`. Held it hears, let go it stops, and 88 points away from where the finger went
/// down it drops what was said. A short press, and VoiceOver, begin with one press and end with the next.
struct SayButton: View {
    /// Where it is: at a draft's foot, over a film on the whole screen, in a box that is written in
    nonisolated enum Place { case foot, film, box }
    let saying: Saying
    let place: Place
    @Environment(\.accessibilityReduceMotion) private var still
    /// Goes back also when iOS takes the finger away: a call, an alert
    @GestureState private var touches = false

    init(_ saying: Saying, _ place: Place) { (self.saying, self.place) = (saying, place) }

    var body: some View {
        let hears = saying.now != nil, slips = saying.slips, grows = hears && !slips, isBox = place == .box
        let size: CGFloat = isBox ? Size.touch : 64
        icon(isBox ? (hears ? 20 : 24) : 28)
            .foregroundStyle(slips ? Color.fail : hears ? .onYou : Hearing.shared.got != nil ? .ink3 : place == .film ? .white : .ink)
            .frame(width: size, height: size)
            .background { ground(hears, slips) }
            .background { if grows { Loudness(spread: isBox ? 0.42 : 0.62) } }
            .overlay { if let got = Hearing.shared.got { Fetched(share: got) } }
            .scaleEffect(grows && !still ? isBox ? 1.3 : 1.12 : 1)
            // Grown it stays as far from the box's edge
            .offset(x: grows && isBox && !still ? -6 : 0)
            .contentShape(.circle)
            .animation(.ease, value: hears).animation(.ease, value: slips)
            // The finger's own way is counted and not where it is over the button, which may move meanwhile: a field grows, a keyboard goes. And before the
            // page's gestures, since a finger that goes to the right here doesn't close it
            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).updating($touches) { _, touches, _ in touches = true }
                .onChanged {
                    saying.down()
                    saying.moved(off: hypot($0.translation.width, $0.translation.height) > 88)
                }
                .onEnded { _ in saying.up() })
            .onChange(of: touches) { if !touches { saying.up() } }
            .accessibilityElement().accessibilityLabel(isBox ? W.speakHere : W.speak).accessibilityHint(W.speakHow).accessibilityValue(hears ? W.listening : "")
            .accessibilityAddTraits([.isButton, .startsMediaSession]).accessibilityAction { saying.press() }
    }

    @ViewBuilder private func icon(_ size: CGFloat) -> some View {
        if saying.slips { FixedIcon(.close, size) } else if saying.stays { FixedIcon(.check, size) } else { FixedIcon(.mic, size) }
    }

    @ViewBuilder private func ground(_ hears: Bool, _ slips: Bool) -> some View {
        if slips {
            Circle().fill(place == .film ? Color.overPicture : .raised).overlay { Circle().strokeBorder(.fail, lineWidth: 2) }
        } else if hears { Circle().fill(.you) } else {
            switch place {
            case .foot: Color.clear.floats(in: .circle)
            case .film: Circle().fill(.white.opacity(0.18))
            case .box: EmptyView()
            }
        }
    }
}

/// How loud the person speaks, as a disc behind the button. It alone is drawn anew ten times a second
private struct Loudness: View {
    let spread: Double
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let loud = Hearing.shared.loud
        Circle().fill(.you).opacity(still ? loud * 0.4 : 0.24).scaleEffect(still ? 1.3 : 1 + loud * spread).animation(.linear(duration: 0.12), value: loud)
    }
}

/// How much of the language is on the phone
private struct Fetched: View {
    let share: Double
    var body: some View {
        Circle().trim(from: 0, to: share).stroke(.ink2, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).padding(1.5)
            .animation(.linear(duration: 0.3), value: share)
    }
}
