import SwiftUI

/// A field that grows with what is written in it: `MessageField(W.ask, text: $words)`. Its box is `.composer()`.
struct MessageField: View {
    let prompt: String
    @Binding var text: String
    var lines: ClosedRange<Int> = 1...5
    /// What VoiceOver calls it
    var label = W.message
    @Environment(\.dynamicTypeSize) private var size

    init(_ prompt: String, text: Binding<String>, lines: ClosedRange<Int> = 1...5, label: String = W.message) {
        (self.prompt, _text, self.lines, self.label) = (prompt, text, lines, label)
    }

    var body: some View {
        TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(.ink3), axis: .vertical)
            // Of large letters fewer lines, so that the page over the keyboard keeps some room
            .textFieldStyle(.plain).lineLimit(size.isAccessibilitySize ? 1...min(3, lines.upperBound) : lines).type(.body).foregroundStyle(.ink).tint(.you).padding(.vertical, 8)
    }
}

extension View {
    /// The box at the foot of a page that a message is written in: it floats, as far from the screen's sides as the places, and keeps 8 over it.
    /// `leading`: before the words; a button there stands as far from the edge as the one behind them
    func composer(leading: CGFloat = 20) -> some View {
        padding(.leading, leading).padding([.trailing, .vertical], 4).frame(minHeight: 52)
            .floats(in: .rect(cornerRadius: Radius.box, style: .continuous)).padding(.horizontal, Space.float).padding(.top, 8)
    }
}

/// A field of one line to look for something in: `SearchField(W.searchChats, text: $words)`
struct SearchField: View {
    let prompt: String
    @Binding var text: String
    @FocusState private var writes: Bool

    init(_ prompt: String, text: Binding<String>) { (self.prompt, _text) = (prompt, text) }

    var body: some View {
        HStack(spacing: 8) {
            FixedIcon(.search).foregroundStyle(.ink3)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(.ink3)).textFieldStyle(.plain).type(.body).foregroundStyle(.ink).tint(.you)
                .focused($writes).submitLabel(.search).autocorrectionDisabled()
            if !text.isEmpty { RoundButton(.close, W.close) { text = "" }.padding(.trailing, -Space.float) }
        }
        .padding(.horizontal, Space.float).frame(minHeight: 48).washed(in: .rect(cornerRadius: 24))
        .overlay { if writes { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.rule, lineWidth: 1.5) } }
        .contentShape(.rect).onTapGesture { writes = true }
    }
}
