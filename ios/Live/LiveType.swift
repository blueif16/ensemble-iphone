import SwiftUI

extension View {
    /// Words as what they are, as `type` says it in the app (Ensemble/Look/Type.swift). That one draws Newsreader's letters itself, so that no Å is cut; whether iOS
    /// does that for a program that isn't running when its widget is seen, Apple doesn't say. Here iOS makes the lines as high as they are to be.
    func typed(_ kind: Kind, _ face: Face? = nil) -> some View { letters(face ?? kind.face, kind.size, line: kind.line, close: kind.close, grows: kind.grows) }

    /// In a size that only stands here. `line` and `close`: in letters' sizes, as in `Kind`
    @ViewBuilder func letters(_ face: Face, _ size: CGFloat, line: CGFloat, close: CGFloat = 0, grows: Font.TextStyle = .body) -> some View {
        let set = font(.custom(face.rawValue, size: size, relativeTo: grows)).tracking(close * size)
        if #available(macOS 26.0, *) { set.lineHeight(.multiple(factor: line)) } else { set }
    }
}
