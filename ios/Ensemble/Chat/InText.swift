import SwiftUI

/// A picture of the computer's in its own shape, not larger than it is. It stands in a text; when it can't be had, its words do.
struct InText: View {
    let chat: String
    let path: String
    let words: String
    @Environment(\.highest) private var highest
    @State private var size: CGSize?
    @State private var missing = false

    var body: some View {
        if missing { Text(words.isEmpty ? W.noPicture : words).type(.text).foregroundStyle(.ink3) } else {
            let its = size ?? Shapes.of(chat, path)
            InShape(ratio: Shapes.ratio(its), most: highest, widest: its?.width ?? .infinity) {
                Picture(chat: chat, path: path, fills: false, says: true, words: words.isEmpty ? nil : words) { came($0) }.background(its == nil ? Color.wash : .clear)
            }
            .clipShape(.rect(cornerRadius: Radius.picture, style: .continuous))
        }
    }

    private func came(_ its: CGSize?) {
        guard let its else { return missing = true }
        Shapes.known(chat, path, its)
        if size != its { size = its }
    }
}

/// How large the pictures are that were seen, so that one that is shown again takes its room at once and nothing under it moves
enum Shapes {
    private static var all: [String: CGSize] = [:]
    static func of(_ chat: String, _ path: String?) -> CGSize? { path.flatMap { all["\(chat)|\($0)"] } }
    static func known(_ chat: String, _ path: String, _ size: CGSize) { all["\(chat)|\(path)"] = size }
    /// Most are as wide as a film
    static func ratio(_ size: CGSize?) -> CGFloat { size.map { $0.width / max(1, $0.height) } ?? 16 / 9 }
}
