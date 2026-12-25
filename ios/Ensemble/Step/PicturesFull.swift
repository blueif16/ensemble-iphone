import SwiftUI

/// The pictures alone on the whole screen: turned as in the page, larger with two fingers or a double tap
struct PicturesFull: View {
    let chat: String
    let paths: [String]
    @Binding var at: Int
    /// This one was seen in its full size, and is this file: its SHA-256
    var shows: (_ path: String, _ version: String?) -> Void = { _, _ in }
    let close: () -> Void
    @State private var isNear = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(paths.indices, id: \.self) { i in
                        Near(chat: chat, path: paths[i], isNear: $isNear, inFront: i == at, shows: shows).containerRelativeFrame([.horizontal, .vertical]).accessibilityLabel(W.ofMany(i + 1, paths.count))
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging).scrollPosition(id: Binding(get: { at }, set: { if let i = $0, i != at { at = i } })).scrollDisabled(isNear || paths.count < 2).ignoresSafeArea()
            HStack {
                if paths.count > 1 { OnPicture(words: W.ofMany(at + 1, paths.count)).monospacedDigit().padding(.leading, -12) }
                Spacer()
                WhiteButton(.close, W.close, act: close).floats(in: .circle, tint: .onDark, answers: true)
            }
            .padding(.horizontal, Space.float)
        }
        .environment(\.colorScheme, .dark).withoutClock()
        .accessibilityAction(.escape, close)
    }
}

/// One of them, which can be looked at from near
private struct Near: View {
    let chat, path: String
    @Binding var isNear: Bool
    let inFront: Bool
    let shows: (String, String?) -> Void
    @State private var version: String?
    @State private var scale: CGFloat = 1
    @State private var shift = CGSize.zero
    @State private var room = CGSize.zero
    @State private var size: CGSize?
    /// How it was when the fingers came down
    @State private var had: (scale: CGFloat, shift: CGSize)?
    @Environment(\.accessibilityReduceMotion) private var still
    private static let most: CGFloat = 6

    var body: some View {
        Picture(chat: chat, path: path, size: .full, fills: false, says: true, zoom: scale > 1.2 ? 3 : 1, came: { size = $0 }, shows: { version = $0 })
            .scaleEffect(scale).offset(shift)
            .contentShape(.rect)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
            .gesture(tap)
            .gesture(drag, isEnabled: scale > 1)
            .simultaneousGesture(pinch)
            .onChange(of: scale > 1) { if inFront { isNear = scale > 1 } }
            .onChange(of: inFront) { if !inFront { (scale, shift) = (1, .zero) } }
            // The ones beside it are made ready too, and weren't seen by that
            .onChange(of: inFront ? version : nil, initial: true) { if inFront, version != nil { shows(path, version) } }
    }

    private var tap: some Gesture {
        SpatialTapGesture(count: 2).onEnded { tap in
            withAnimation(still ? nil : .settle) { if scale > 1 { (scale, shift) = (1, .zero) } else { take(2.5, about: tap.location, from: (1, .zero)) } }
        }
    }
    private var pinch: some Gesture {
        MagnifyGesture().onChanged { its in
            let from = had ?? (scale, shift)
            had = from
            take(min(Self.most, max(0.8, from.scale * its.magnification)), about: its.startLocation, from: from)
        }
        .onEnded { _ in
            had = nil
            withAnimation(still ? nil : .settle) { if scale <= 1 { (scale, shift) = (1, .zero) } else { shift = held(shift) } }
        }
    }
    private var drag: some Gesture {
        DragGesture().onChanged { its in
            let from = had ?? (scale, shift)
            had = from
            shift = CGSize(width: from.shift.width + its.translation.width, height: from.shift.height + its.translation.height)
        }
        .onEnded { _ in
            had = nil
            withAnimation(still ? nil : .settle) { shift = held(shift) }
        }
    }

    /// The place under the fingers stays there
    private func take(_ to: CGFloat, about at: CGPoint, from: (scale: CGFloat, shift: CGSize)) {
        let k = to / from.scale, x = at.x - room.width / 2, y = at.y - room.height / 2
        scale = to
        shift = held(CGSize(width: x - (x - from.shift.width) * k, height: y - (y - from.shift.height) * k))
    }
    /// Never further than its own edge
    private func held(_ by: CGSize) -> CGSize {
        let shape = Shapes.ratio(size), width = min(room.width, room.height * shape), height = width / shape
        let x = max(0, (width * scale - room.width) / 2), y = max(0, (height * scale - room.height) / 2)
        return CGSize(width: min(x, max(-x, by.width)), height: min(y, max(-y, by.height)))
    }
}
