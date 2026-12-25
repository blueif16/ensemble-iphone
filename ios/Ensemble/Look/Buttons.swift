import SwiftUI

// The buttons: `Button(W.approve) { … }.buttonStyle(MainButton(wide: true))`. With an icon: `Button { … } label: { Named(W.look, .play) }`. Each is as wide
// as its words, or takes the room there is (`wide`); `low` is the one in a row or in the pill.

/// The one thing the person came for, in their colour. There is one on a screen.
struct MainButton: ButtonStyle {
    var wide = false, low = false
    func makeBody(configuration: Configuration) -> some View { Pill(configuration: configuration, wide: wide, low: low, ink: .onYou, fill: .you) }
}
/// Everything else that is a button. `danger`: it takes something away
struct TintedButton: ButtonStyle {
    var wide = false, low = false, danger = false
    func makeBody(configuration: Configuration) -> some View { Pill(configuration: configuration, wide: wide, low: low, ink: danger ? .fail : .ink) }
}
/// One that floats over a page, on glass: "New chat" over a project
struct GlassButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PillFace(fill: .clear) { configuration.label }.contentShape(.rect(cornerRadius: Radius.button))
            .floats(in: .rect(cornerRadius: Radius.button, style: .continuous), answers: true)
    }
}
/// Words that lead somewhere, underlined: for what is rarely wanted. `small`: in a line of small words
struct LinkButton: ButtonStyle {
    var danger = false, small = false
    func makeBody(configuration: Configuration) -> some View {
        let kind = small ? Kind.small : .strong
        configuration.label.font(.custom(Face.medium.rawValue, size: kind.size, relativeTo: kind.grows)).type(kind)
            .underline(color: .rule).foregroundStyle(danger ? Color.fail : .ink)
            .frame(minHeight: Size.touch).contentShape(.rect).opacity(configuration.isPressed ? 0.5 : 1)
    }
}

extension EnvironmentValues {
    nonisolated private struct IsNew: EnvironmentKey { static let defaultValue = false }
    /// A button that can be pressed in a moment, and looks so already (`onceRead`)
    var isNew: Bool {
        get { self[IsNew.self] }
        set { self[IsNew.self] = newValue }
    }
    fileprivate var looksOn: Bool { isEnabled || isNew }
}

/// What the buttons are made of. Without a `fill` it is washed.
struct Pill: View {
    let configuration: ButtonStyle.Configuration
    var wide = false, low = false
    var ink: Color = .ink
    var fill: Color?
    var ring: Color?
    @Environment(\.looksOn) private var enabled

    var body: some View {
        PillFace(wide: wide, low: low, ink: enabled ? ink : .ink3, fill: enabled ? fill : nil, ring: ring) { configuration.label }
            .contentShape(.rect(cornerRadius: Radius.button))
            .scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.ease, value: configuration.isPressed)
    }
}

/// A button's look alone, on a card that is one button as a whole: `PillFace(W.look, icon: .play)`
struct PillFace<Words: View>: View {
    var wide = false, low = false
    var ink: Color = .ink
    var fill: Color?
    var ring: Color?
    @ViewBuilder let words: Words
    @Environment(\.onCard) private var onCard

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.button, style: .continuous)
        words
            .labelStyle(Beside()).type(.strong).multilineTextAlignment(.center).foregroundStyle(ink)
            .padding(.horizontal, low ? 20 : 24).padding(.vertical, low ? 8 : 12)
            .frame(minHeight: low ? Size.touch : 52).frame(maxWidth: wide ? .infinity : nil)
            .background { shape.fill(fill ?? (onCard ? .washOnCard : .wash)) }
            .overlay { if let ring { shape.strokeBorder(ring, lineWidth: 1.5) } }
    }
    private struct Beside: LabelStyle {
        func makeBody(configuration: Configuration) -> some View { HStack(spacing: 8) { configuration.icon; configuration.title } }
    }
}
extension PillFace where Words == Named {
    init(_ words: String, icon: AppIcon.Name? = nil, wide: Bool = false) {
        self.init(wide: wide, ink: .onYou, fill: .you) { Named(words, icon) }
    }
}

/// A button's words with their icon
struct Named: View {
    let words: String
    let icon: AppIcon.Name?
    init(_ words: String, _ icon: AppIcon.Name?) { (self.words, self.icon) = (words, icon) }
    var body: some View {
        HStack(spacing: 8) {
            if let icon { FixedIcon(icon, Size.inButton).padding(.leading, -4) }
            Text(words)
        }
    }
}

/// A round button with an icon alone: `RoundButton(.close, W.close) { … }`. Over a page it floats: `.floats(in: .circle, answers: true)`; in the bar at
/// a page's top the system gives it its glass.
struct RoundButton: View {
    let icon: AppIcon.Name
    let words: String
    let act: () -> Void
    init(_ icon: AppIcon.Name, _ words: String, act: @escaping () -> Void) { (self.icon, self.words, self.act) = (icon, words, act) }

    var body: some View {
        Button(action: act) { FixedIcon(icon, Size.icon) }.buttonStyle(Style()).accessibilityLabel(words)
    }
    struct Style: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.foregroundStyle(.ink).frame(width: Size.touch, height: Size.touch).contentShape(.circle)
                .scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.ease, value: configuration.isPressed)
        }
    }
}

/// The round button beside what is written, orange once there is something to send: `Button { … } label: { FixedIcon(.up) }.buttonStyle(SendButton())`.
/// `quiet`: as a chat's is while nothing is written, when it is also Stop: washed, and its icon as dark as words
struct SendButton: ButtonStyle {
    var quiet = false
    func makeBody(configuration: Configuration) -> some View { Disc(configuration: configuration, quiet: quiet) }

    private struct Disc: View {
        let configuration: ButtonStyle.Configuration
        let quiet: Bool
        @Environment(\.looksOn) private var enabled
        var body: some View {
            let sends = enabled && !quiet
            configuration.label.foregroundStyle(sends ? Color.onYou : quiet ? .ink : .ink3).frame(width: Size.touch, height: Size.touch)
                .background(sends ? Color.you : .washDeep, in: .circle).contentShape(.circle).animation(.ease, value: sends)
                .scaleEffect(configuration.isPressed ? 0.95 : 1).animation(.ease, value: configuration.isPressed)
        }
    }
}

/// A row that opens something: the whole of it answers, from edge to edge, and it is washed while it is held
struct RowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(.rect).background(configuration.isPressed ? Color.wash : .clear) }
}
/// A card that opens something gives way a little
struct CardButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.985 : 1).animation(.ease, value: configuration.isPressed)
    }
}

/// On or off, with its words before it and what it means under them
struct SwitchRow: View {
    let words: String
    let about: String?
    let on: Bool
    let turn: () -> Void
    init(_ words: String, about: String? = nil, on: Bool, turn: @escaping () -> Void) { (self.words, self.about, self.on, self.turn) = (words, about, on, turn) }
    var body: some View {
        Toggle(isOn: Binding { on } set: { _ in turn() }) {
            VStack(alignment: .leading, spacing: 0) {
                Text(words).type(.body).foregroundStyle(.ink)
                if let about { Text(about).type(.small).foregroundStyle(.ink2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch).tint(.on).padding(.vertical, 8).frame(minHeight: 56)
    }
}

/// One of a few, side by side: `Picks(all, picked: x) { words($0) } pick: { … }`
struct Picks<Value: Hashable>: View {
    let all: [Value]
    let picked: Value
    var small = false
    let words: (Value) -> String
    let pick: (Value) -> Void
    @Namespace private var space

    var body: some View {
        HStack(spacing: 0) {
            ForEach(all, id: \.self) { one in
                Button { pick(one) } label: {
                    Text(words(one)).type(small ? .small : .strong).lineLimit(1).fixedSize()
                        .padding(.horizontal, small ? 12 : 16).frame(minHeight: Size.touch)
                        .foregroundStyle(one == picked ? Color.ink : .ink2)
                        .background { if one == picked { Capsule().fill(.washDeep).matchedGeometryEffect(id: "picked", in: space) } }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain).accessibilityAddTraits(one == picked ? .isSelected : [])
            }
        }
        .padding(4).washed(in: .capsule)
        .animation(.settle, value: picked).sensoryFeedback(.selection, trigger: picked)
    }
}
