import SwiftUI

/// The sheet over another app: what is shared, what it is for, and where it goes
struct ShareSheet: View {
    @Bindable var sharing: Sharing
    /// Back to the other app
    let close: (_ sent: Bool) -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var isRead

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let refuses = sharing.refuses { says(refuses.title, refuses.words) } else {
                    things
                    TextField(W.shareWhat, text: $sharing.words, prompt: Text(W.shareWhat).foregroundStyle(.ink3), axis: .vertical)
                        .textFieldStyle(.plain).lineLimit(1...4).type(.title).foregroundStyle(.ink).tint(.you).padding(.horizontal, Space.edge).padding(.top, 18)
                    Heading(W.shareTo, .head).padding(.horizontal, Space.edge).padding(.top, 24).padding(.bottom, 6)
                    places
                }
            }
            .frame(maxWidth: Size.column, alignment: .leading).frame(maxWidth: .infinity).disabled(sharing.sent != nil)
        }
        .scrollDismissesKeyboard(.interactively)
        .crown { bar }
        .safeAreaInset(edge: .bottom, spacing: 0) { if sharing.refuses == nil { foot } }
        .background { Color.paper.ignoresSafeArea() }
        .sensoryFeedback(.selection, trigger: sharing.goes).sensoryFeedback(.success, trigger: sharing.sent)
        .task(id: sharing.sent) {
            guard let sent = sharing.sent else { return }
            AccessibilityNotification.Announcement(W.onItsWay(sent.name)).post()
            // Long enough to be read, or heard
            try? await Task.sleep(for: .seconds(isRead ? 2.5 : 0.9))
            close(true)
        }
    }

    private var bar: some View {
        ZStack {
            Heading(PRODUCT, .head).dynamicTypeSize(...DynamicTypeSize.accessibility1)
            HStack(spacing: 0) {
                RoundButton(.close, W.close, act: leave).floats(in: .circle, answers: true)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, Space.float).padding(.top, 16).padding(.bottom, 12)
    }

    private func leave() {
        sharing.cancel()
        close(false)
    }

    // ---------- what is shared ----------

    @ViewBuilder private var things: some View {
        let why = sharing.why
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(sharing.things) { one in
                    FileTile(image: one.image, name: one.name, isSeen: one.isSeen, bytes: one.bytes, seconds: one.seconds, state: sharing.state(one), large: true, takeOut: {
                        withAnimation(.ease) { sharing.remove(one.id) }
                        if sharing.things.isEmpty { leave() }
                    })
                }
            }
            .padding(.horizontal, Space.edge)
        }
        .scrollIndicators(.hidden).scrolledByHand()
        .sensoryFeedback(.error, trigger: why) { $1 != nil }
        .onChange(of: why) { if let why { AccessibilityNotification.Announcement(why).post() } }
        if let why { Text(why).type(.small).foregroundStyle(.fail).padding(.horizontal, Space.edge).padding(.top, 6) }
    }

    // ---------- where it goes ----------

    @ViewBuilder private var places: some View {
        let computers = sharing.to?.computers ?? [], several = computers.count > 1
        ForEach(computers) { c in row(.new(on: c.id), several ? W.newOn(c.name) : W.newChat) { FixedIcon(.pen) } }
        ForEach(sharing.to?.chats ?? []) { chat in
            row(.chat(chat.id), chat.title, at: several ? computers.first { $0.id == chat.computer }?.name : nil) { Logo(chat.agent) }
        }
    }

    private func row(_ goes: Sharing.Goes, _ title: String, at computer: String? = nil, @ViewBuilder _ mark: () -> some View) -> some View {
        let picked = sharing.goes == goes
        return Button { sharing.goes = goes } label: {
            HStack(spacing: Space.beside) {
                mark().frame(width: Size.ring, height: Size.ring)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).type(.body).lineLimit(2)
                    if let computer { Text(computer).type(.small).foregroundStyle(.ink2) }
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                FixedIcon(.check).foregroundStyle(.youInk).opacity(picked ? 1 : 0)
            }
            .foregroundStyle(.ink).padding(.horizontal, Space.edge).padding(.vertical, 8).frame(minHeight: 60)
        }
        .buttonStyle(RowButton()).accessibilityAddTraits(picked ? .isSelected : [])
    }

    private var foot: some View {
        ZStack {
            if let sent = sharing.sent {
                HStack(spacing: 8) {
                    FixedIcon(.check)
                    Text(W.onItsWay(sent.name)).type(.strong)
                }
                .foregroundStyle(.done).frame(minHeight: 52).transition(.opacity)
            } else { Button(W.send, action: sharing.send).buttonStyle(MainButton(wide: true)).disabled(!sharing.canSend).transition(.opacity) }
        }
        .animation(.ease, value: sharing.sent)
        .frame(maxWidth: Size.column).padding(.horizontal, Space.float).padding(.top, 20).padding(.bottom, 8).frame(maxWidth: .infinity)
        .background { LinearGradient(stops: [.init(color: .paper.opacity(0), location: 0), .init(color: .paper, location: 0.3)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
    }

    // ---------- nothing goes from this phone ----------

    private func says(_ title: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(title, .title)
            Text(words).type(.body).foregroundStyle(.ink)
            Button(W.close, action: leave).buttonStyle(TintedButton(wide: true)).padding(.top, 12)
        }
        .padding(.horizontal, Space.edge)
    }
}
