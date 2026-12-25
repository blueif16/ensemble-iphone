import SwiftUI

/// A photo or a file that goes with a message, small: a picture is cut to a square, everything else is its name. The app has them and its share sheet.
/// That it is still made ready or goes up isn't seen before the message is sent; VoiceOver says it.
struct FileTile: View {
    let image: CGImage?
    let name: String
    /// A photo or a film: it has a picture, or will have
    let isSeen: Bool
    var bytes: Int?
    var seconds: Double?
    let state: FileState
    /// In the message box it is small, on a page larger
    var large = false
    /// Shows it large
    var open: (() -> Void)?
    let takeOut: () -> Void

    private var side: CGFloat { large ? 96 : 72 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: large ? Radius.picture : Radius.cell, style: .continuous)
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill).frame(width: side, height: side).clipShape(shape)
                    .opacity(isBad ? 0.4 : 1).overlay { shape.strokeBorder(.edge, lineWidth: 1) }
            } else if isSeen, state == .making {
                // Out of iCloud a film can take a while
                ProgressView().controlSize(.small).frame(width: side, height: side).background(.washDeep, in: shape)
            } else { words.frame(width: 176, height: side, alignment: .topLeading).background(.washDeep, in: shape) }
        }
        .overlay { if isBad { shape.strokeBorder(.fail, lineWidth: 2) } }
        .overlay(alignment: .bottomLeading) { if let seconds, image != nil { FilmLength(seconds: seconds).padding(.leading, 6).padding(.bottom, 5) } }
        .contentShape(.rect).onTapGesture { open?() }
        .accessibilityElement(children: .ignore).accessibilityLabel(called).accessibilityValue(says)
        .accessibilityAddTraits(open == nil ? [] : .isButton).accessibilityAction { open?() }.accessibilityAction(named: W.remove, takeOut)
        .overlay(alignment: .topTrailing) {
            Button(action: takeOut) {
                FixedIcon(.close, 14).foregroundStyle(.white).frame(width: 24, height: 24).background(.overPicture, in: .circle).frame(width: Size.touch, height: Size.touch).contentShape(.rect)
            }
            .buttonStyle(CardButton()).onceRead().offset(x: 6, y: -6).accessibilityHidden(true)
        }
    }

    /// Its name, and how large it is
    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: called).foregroundStyle(.ink).lineLimit(2)
            if let bytes { Text(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)).type(.tab).foregroundStyle(.ink2) }
        }
        // It keeps its size, so its letters do too
        .type(.small).dynamicTypeSize(...DynamicTypeSize.large).padding(.leading, 12).padding(.trailing, 38).padding(.top, large ? 14 : 9)
    }

    private var called: String { image != nil || name.isEmpty ? isSeen ? seconds.map(W.filmOf) ?? W.noPicture : W.aFile : name }
    private var isBad: Bool { if case .bad = state { true } else { false } }
    private var says: String { switch state { case .making: W.makesReady; case .going(let share): W.goesUp(share); case .there: ""; case .bad(let why): why } }
}

/// How long a film is, on its picture
struct FilmLength: View {
    let seconds: Double
    var body: some View {
        Text(W.clock(seconds, tenths: false)).type(.tab).monospacedDigit().dynamicTypeSize(...DynamicTypeSize.large).foregroundStyle(.white).padding(.horizontal, 6)
            .background(.overPicture, in: .rect(cornerRadius: 9))
    }
}
