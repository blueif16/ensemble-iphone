import SwiftUI

/// Pictures: several beside each other from edge to edge, one alone in its own shape. `sent`: the person sent them, so they are small and at the right.
/// One that is pressed grows over the whole screen, and goes back into its place.
struct Album: View {
    let chat: String
    let paths: [String]
    var sent = false
    @Environment(\.highest) private var highest
    @State private var at = 0
    @State private var full = false
    @Namespace private var space

    var body: some View {
        Group {
            if paths.count == 1 { one(0) { Whole(chat: chat, path: paths[0], most: highest, widest: sent ? 200 : .infinity) } } else if sent {
                SentSquares(count: paths.count) { i in one(i, round: Radius.cell) { Color.wash.overlay { Picture(chat: chat, path: paths[i], says: true) } } }
            } else { row }
        }
        .cover($full, from: "\(at)", in: space) { PicturesFull(chat: chat, paths: paths, at: $at) { full = false } }
    }

    private var row: some View {
        let size = CGSize(width: 272, height: 153)
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(paths.indices, id: \.self) { i in one(i) { Color.wash.overlay { Picture(chat: chat, path: paths[i], says: true) }.frame(width: size.width, height: size.height) } }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).contentMargins(.horizontal, Space.edge, for: .scrollContent)
        .frame(height: size.height).padding(.horizontal, -Space.edge)
    }

    private func one(_ i: Int, round: CGFloat = Radius.picture, @ViewBuilder _ picture: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: round, style: .continuous)
        return Button { (at, full) = (i, true) } label: { picture().clipShape(shape).overlay { shape.strokeBorder(.edge, lineWidth: 1) } }
            .buttonStyle(CardButton()).matchedTransitionSource(id: "\(i)", in: space) { $0.clipShape(shape) }
            .accessibilityLabel(paths.count > 1 ? "\(W.noPicture) \(i + 1)" : W.noPicture)
    }
}

/// Several that the person sent, as squares, two beside each other and an odd one at the right
struct SentSquares<One: View>: View {
    let count: Int
    @ViewBuilder let one: (Int) -> One

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            ForEach(0..<(count + 1) / 2, id: \.self) { row in
                HStack(spacing: 4) { ForEach(row * 2..<min(row * 2 + 2, count), id: \.self) { one($0).frame(width: 132, height: 132) } }
            }
        }
    }
}

/// A picture in its own shape, as far as that is known
private struct Whole: View {
    let chat, path: String
    let most, widest: CGFloat
    @State private var size: CGSize?

    var body: some View {
        InShape(ratio: Shapes.ratio(size ?? Shapes.of(chat, path)), most: most, widest: widest) {
            Picture(chat: chat, path: path, says: true) { its in
                guard let its else { return }
                Shapes.known(chat, path, its)
                if size != its { size = its }
            }
            .background(.wash)
        }
    }
}

/// As wide as there is room, up to `widest`, and as high as that makes it; narrower where it would get higher than `most`
nonisolated struct InShape: Layout {
    let ratio, most: CGFloat
    var widest = CGFloat.infinity

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let room = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 320, width = min(room, widest, most * ratio)
        return CGSize(width: width, height: width / max(ratio, 0.1))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}
