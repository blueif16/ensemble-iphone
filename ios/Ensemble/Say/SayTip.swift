import SwiftUI

/// What stands over the button: how to go on while they speak, and what came of it afterwards. `hold`: what it is good for here, said once it can hear.
struct SayTip: View {
    let saying: Saying
    let hold: String
    var colour = Color.ink2, side = TextAlignment.center

    var body: some View {
        let words = saying.says(hold: hold)
        ZStack {
            if let words {
                Text(words).type(.small).foregroundStyle(saying.slips ? Color.fail : colour).multilineTextAlignment(side).transition(.opacity)
            }
        }
        .animation(.ease, value: words)
        // While the microphone is on nothing is read into it, and what came of it is said once (`speaks`)
        .accessibilityHidden(true)
    }
}

extension View {
    /// What a button beside the microphone's does while they speak: it goes, and its room stays
    func givesWay(to saying: Saying) -> some View {
        let hears = saying.now != nil
        return opacity(hears ? 0 : 1).allowsHitTesting(!hears).accessibilityHidden(hears).animation(.ease, value: hears)
    }

    /// For a row with the button: what is said over it afterwards, on a ground of its own, and at its left the way out of what goes on without a finger
    func saysOver(_ saying: Saying, hold: String) -> some View {
        overlay(alignment: .top) { if saying.now == nil { OverRow(saying: saying, hold: hold).alignmentGuide(.top) { $0[.bottom] } } }
            .overlay(alignment: .leading) { if saying.stays { SayCancel(saying: saying).padding(.leading, 32) } }
    }
}

/// The same as a line of its own over a box that is written in, also while they speak
struct SayLine: View {
    let saying: Saying
    let hold: String
    var body: some View { SayTip(saying: saying, hold: hold).padding(.horizontal, saying.stays ? 96 : Space.edge).frame(maxWidth: .infinity, minHeight: Size.touch).dynamicTypeSize(...DynamicTypeSize.accessibility1) }
}

private struct OverRow: View {
    let saying: Saying
    let hold: String

    var body: some View {
        let isThere = saying.says(hold: hold) != nil
        SayTip(saying: saying, hold: hold).padding(.horizontal, Space.edge).padding(.top, 36).padding(.bottom, 12).frame(maxWidth: .infinity)
            .background { if isThere { LinearGradient(stops: [.init(color: .paper.opacity(0), location: 0), .init(color: .paper, location: 0.4)], startPoint: .top, endPoint: .bottom).transition(.opacity) } }
            .animation(.ease, value: isThere).allowsHitTesting(false).dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

extension Saying {
    func says(hold: String) -> String? { tip?.words(hold: hold) ?? Hearing.shared.coming }
}

extension Hearing {
    /// Which language iOS is fetching
    var coming: String? { got == nil ? nil : tongue.map { W.getting($0.name) } }
}

extension Saying.Tip {
    func words(hold: String) -> String {
        switch self {
        case .slide: W.slideOff
        case .letGo: W.letGo
        case .again: W.pressAgain
        case .hold: hold
        case .nothing: W.nothingHeard
        case .broke(let some): some ? W.brokeOff : W.notHeard
        case .away(let name): W.cantGet(name)
        case .failed(let name): W.didntGet(name)
        case .strange(let name): W.cantWrite(name)
        }
    }
}
