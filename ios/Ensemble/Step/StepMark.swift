import SwiftUI

/// How a step stands: done, at work, broken off, where the person comes in (filled while it is their turn), or still to come
struct StepMark: View {
    let kind: FrameKind
    /// The person comes in there
    let withYou: Bool

    init(_ line: StepLine) { (kind, withYou) = (line.kind, line.step.human != nil) }

    var body: some View {
        switch kind {
        case .made, .passed: FixedIcon(.check, 20).foregroundStyle(.done)
        case .yours: dot(14, .you)
        case .skipped: dot(6, .rule)
        case .broke: dot(8, .fail)
        case .now, .held, .unsure, .gate, .later:
            if withYou { Circle().strokeBorder(.you, lineWidth: 2).frame(width: 14, height: 14) } else if kind == .now { dot(8, .work) } else { dot(6, .rule) }
        }
    }
    private func dot(_ size: CGFloat, _ colour: Color) -> some View { Circle().fill(colour).frame(width: size, height: size) }
}
