import SwiftUI

/// Looking around with an example (Core/Example.swift): the app's own pages, and over them for as long as it lasts that it is one, and the press that leaves
/// it. Then nothing of it is left on the phone.
struct LookingAround: View {
    let phone: Phone
    let leave: () -> Void
    @State private var ways = Ways()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.float) {
                Text(W.isExample).type(.small).foregroundStyle(.ink2)
                Spacer(minLength: 0)
                Button(W.leaveExample, action: leave).buttonStyle(LinkButton(small: true)).fixedSize()
            }
            .padding(.horizontal, Space.edge).dynamicTypeSize(...DynamicTypeSize.accessibility1)
            MainView(code: .constant(nil)).asksBeforeLeaving()
        }
        .background(.paper)
        .environment(phone).environment(ways)
        .task { await phone.wake() }
        .onDisappear { Task { await phone.endExample() } }
    }
}

/// The way into it, where a phone gets connected for the first time
struct ExampleLink: View {
    @Environment(Ways.self) private var ways
    var body: some View { Button(W.lookAround) { ways.example = .example() }.buttonStyle(LinkButton(small: true)) }
}
