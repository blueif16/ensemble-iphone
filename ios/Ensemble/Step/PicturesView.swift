import SwiftUI

/// The pictures of a draft on the table, one after the other at the width there is, and under them all of them, to go through by thumb. A tap shows them
/// alone on the whole screen; while a note is written it says where that belongs.
struct PicturesView: View {
    let desk: StepDesk
    let paths: [String]
    let most: CGFloat
    let free: CGSize
    let lies: Lying
    @State private var first: CGSize?
    @State private var full = false
    @Namespace private var space

    private var at: Int { desk.picture.flatMap { paths.firstIndex(of: $0) } ?? 0 }
    /// A note that is being written goes along
    private func go(_ i: Int) {
        guard i != at else { return }
        desk.picture = paths[i]
        desk.moved()
    }

    var body: some View {
        let shape = Shapes.ratio(first ?? Shapes.of(desk.chat, paths.first)), pins = desk.pins, writing = desk.notes.writing, turned = Binding { at } set: { go($0) }
        VStack(spacing: 0) {
            StageRoom(shape: shape, most: most) {
                Pager(chat: desk.chat, paths: paths, at: turned, pins: pins) { point, i in
                    if writing == nil { (desk.picture, full) = (paths[i], true) } else { go(i); desk.mark(point, on: paths[i]) }
                } came: { size, i in if i == 0 { first = size } }
                .background(.black)
                .overlay(alignment: .bottom) { if writing != nil, StepDesk.spot(writing?.place) == nil { OnPicture(words: W.tapWhere).allowsHitTesting(false) } }
            }
            .grows("pictures", in: space).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { lies.at = $0 }
            if paths.count > 1 {
                // The note says itself which it is on, so the line that does goes first where the keyboard leaves too little room
                let tight = writing != nil && free.height < free.width / shape + Strips.pictures
                PicturesStrip(chat: desk.chat, paths: paths, at: at, pins: pins, go: go).padding(.horizontal, Space.float).padding(.top, 12).padding(.bottom, tight ? 12 : 0)
                if !tight {
                    Text(W.ofMany(at + 1, paths.count)).type(.body).barLetters().monospacedDigit().foregroundStyle(.white).padding(.vertical, 6).padding(.horizontal, 20).frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
                }
            } else { Color.clear.frame(height: 12) }
        }
        .cover($full, from: "pictures", in: space) { PicturesFull(chat: desk.chat, paths: paths, at: turned, shows: desk.shown) { full = false } }
    }
}

private struct Pager: View {
    let chat: String
    let paths: [String]
    @Binding var at: Int
    let pins: [Pin]
    let tap: (CGPoint, Int) -> Void
    let came: (CGSize, Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(paths.indices, id: \.self) { i in
                    OnePicture(chat: chat, path: paths[i], pins: pins.filter { $0.path == paths[i] && $0.spot != nil }) { tap($0, i) } came: { came($0, i) }
                        .containerRelativeFrame([.horizontal, .vertical]).accessibilityLabel(W.ofMany(i + 1, paths.count))
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging).scrollPosition(id: Binding(get: { at }, set: { if let i = $0, i != at { at = i } }))
        .scrollDisabled(paths.count < 2).animation(still ? nil : .settle, value: at)
    }
}

private struct OnePicture: View {
    let chat, path: String
    let pins: [Pin]
    let tap: (CGPoint) -> Void
    let came: (CGSize) -> Void
    @State private var size: CGSize?

    var body: some View {
        Picture(chat: chat, path: path, fills: false, says: true) { its in
            guard let its else { return }
            Shapes.known(chat, path, its)
            size = its
            came(its)
        }
        .overlay { Spots(pins: pins) }
        .contentShape(.rect)
        .onTouch { at, room in tap(CGPoint(x: at.x / room.width * 100, y: at.y / room.height * 100)) }
        .aspectRatio(Shapes.ratio(size ?? Shapes.of(chat, path)), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityAction { tap(CGPoint(x: 50, y: 50)) }
    }
}

/// All of them beside each other, the one in front in a frame, and a dot where a note is. The whole strip answers.
private struct PicturesStrip: View {
    let chat: String
    let paths: [String]
    let at: Int
    let pins: [Pin]
    let go: (Int) -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var width: CGFloat = 0

    var body: some View {
        // Of very many only as many are drawn as can be told apart
        let part = width / CGFloat(paths.count), wide = max(part, 12), shown = max(1, min(paths.count, Int(width / 24)))
        HStack(spacing: 0) { if width > 0 { ForEach(0..<shown, id: \.self) { i in Picture(chat: chat, path: paths[i * paths.count / shown]) } } }
            .asStrip()
            .overlay(alignment: .leading) {
                // Dark at its inner edge, so that it is seen on a white drawing too
                let frame = RoundedRectangle(cornerRadius: Radius.thumb, style: .continuous)
                frame.strokeBorder(.white, lineWidth: 3).background { frame.inset(by: 2).strokeBorder(.overPicture, lineWidth: 2) }
                    .frame(width: wide).offset(x: min(part * CGFloat(at), width - wide)).animation(still ? nil : .ease, value: at)
            }
            .overlay(alignment: .bottomLeading) { ForEach(noted, id: \.self) { StripDot(at: part * (CGFloat($0) + 0.5)) } }
            .contentShape(Rectangle().inset(by: -6))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            // Before the page's own gestures, as on a film's strip
            .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { its in if width > 0 { go(max(0, min(paths.count - 1, Int(its.location.x / part)))) } })
            .sensoryFeedback(.selection, trigger: at).accessibilityHidden(true)
    }

    private var noted: [Int] { paths.indices.filter { i in pins.contains { $0.path == paths[i] && $0.n != nil } } }
}
