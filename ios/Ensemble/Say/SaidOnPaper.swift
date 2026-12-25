import SwiftUI

/// What the person is saying, large on the paper under the film: where the note will stand, and under it the words as they come. It lies over what the
/// draft's paper says otherwise, for as long as they speak.
struct SaidOnPaper: View {
    let saying: Saying
    @ScaledMetric(relativeTo: .body) private var hint: CGFloat = 21
    @ScaledMetric(relativeTo: .title) private var line: CGFloat = 32
    @State private var room: CGFloat = .infinity
    @State private var isHintOver = false

    private struct Turn: Equatable { let isTight, slips: Bool }

    var body: some View {
        ZStack {
            if let now = saying.now { words(now).background { Color.paper.ignoresSafeArea() }.transition(.opacity) }
        }
        .animation(.ease, value: saying.now == nil).allowsHitTesting(saying.now != nil).accessibilityHidden(true)
    }

    private func words(_ now: Saying.Hold) -> some View {
        // Less than four lines: the words get the hint's place once it was there long enough to be read
        let isTight = room < 4 * line, isGone = isTight && isHintOver && !saying.slips
        return VStack(alignment: .leading, spacing: 6) {
            if let at = now.goes.at { Text(at).type(.strong).monospacedDigit().foregroundStyle(saying.slips ? Color.ink3 : .youInk) }
            Newest { SaidWords(now: now).type(.title) }.opacity(saying.slips ? 0.5 : 1)
        }
        .padding(.top, 22).padding(.horizontal, Space.edge).padding(.bottom, isGone ? 6 : 24 + hint)
        .frame(maxWidth: Size.column).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .bottom) { SayTip(saying: saying, hold: "").padding(.horizontal, Space.edge).padding(.bottom, 24).opacity(isGone ? 0 : 1) }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 - 22 - 30 - 24 - hint }
        .animation(.ease, value: isGone)
        .task(id: Turn(isTight: isTight, slips: saying.slips)) {
            isHintOver = false
            guard isTight, !saying.slips else { return }
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { isHintOver = true }
        }
    }
}

/// The words, the last ones paler as long as they may still turn into others. Before the first one stands what is asked
struct SaidWords: View {
    let now: Saying.Hold
    var ink = Color.ink, soft = Color.ink3

    var body: some View {
        let its = now.spoken.halves
        if its.sure.isEmpty, its.soft.isEmpty { Text(W.noteHere).foregroundStyle(soft) } else {
            Text("\(Text(its.sure).foregroundStyle(ink))\(Text(its.soft).foregroundStyle(soft))")
        }
    }
}

/// Words that begin at the top of the room there is, and once they are more than that, end at its foot: the newest line is always whole
private struct Newest<Words: View>: View {
    @ViewBuilder let words: Words
    @ScaledMetric(relativeTo: .title) private var fades: CGFloat = 45
    @State private var isOver = false

    var body: some View {
        GeometryReader { its in
            let room = its.size
            words.fixedSize(horizontal: false, vertical: true).frame(width: room.width, alignment: .leading)
                .onGeometryChange(for: Bool.self) { $0.size.height > room.height + 1 } action: { isOver = $0 }
                .frame(height: room.height, alignment: isOver ? .bottomLeading : .topLeading)
        }
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: isOver ? fades : 0)
                Color.black
            }
            // An Å is higher than its line
            .padding(.top, isOver ? 0 : -8).padding(.horizontal, -8)
        }
    }
}
