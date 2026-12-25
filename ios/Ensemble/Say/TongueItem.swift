import SwiftUI

extension Phone {
    /// The language the person picked to speak in, by its `Tongue.id`. Without one it is the first of the phone's own
    var tongue: String? {
        get { keep[typed: "tongue"]?.string }
        set { keep[typed: "tongue"] = newValue.map(JSON.string) }
    }
}

/// On the person's page: the language that is written down when they speak. It is there for who has several on their phone.
struct TongueItem: View {
    @Environment(Phone.self) private var phone
    @State private var all: [Tongue] = []
    @State private var opens = false

    var body: some View {
        let now = Hearing.shared.tongue
        VStack(spacing: 0) {
            if all.count > 1 {
                Button { opens = true } label: { ItemRow(W.youSpeak, value: now?.name(among: all)) }.buttonStyle(RowButton())
                    .sensoryFeedback(.selection, trigger: now).sheet(isPresented: $opens) { TongueSheet(all: all, now: now) }
            }
        }
        .task {
            await Hearing.shared.wake(phone.tongue)
            all = await Hearing.shared.tongues()
        }
    }
}

private struct TongueSheet: View {
    let all: [Tongue]
    let now: Tongue?
    @Environment(Phone.self) private var phone
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(W.youSpeak, fits: true) {
            Text(W.youSpeakBody).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.bottom, 12)
            ForEach(all) { one in
                Button {
                    phone.tongue = one.id
                    Task { await Hearing.shared.wake(one.id) }
                    dismiss()
                } label: { ItemRow(one.name(among: all), icon: one == now ? .check : nil) }
                    .buttonStyle(RowButton()).accessibilityAddTraits(one == now ? .isSelected : [])
            }
        }
    }
}
