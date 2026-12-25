import SwiftUI

// The computers' workflows, to run: from a new chat one comes here, and from one of them back to a new chat with it. What runs is a chat.

/// All of them, each with what it is for and its steps in one line
struct WorkflowsScreen: View {
    @Environment(Phone.self) private var phone

    var body: some View {
        Paper(lazy: true) {
            Heading(W.workflows).padding(.horizontal, Space.edge).padding(.top, 24).padding(.bottom, 12)
            if phone.workflows.isEmpty, phone.account.live { Nothing(W.noWorkflows) }
            ForEach(phone.workflows) { WorkflowRow(workflow: $0) }
        }
        .topBar(W.workflows, shown: false)
        .watching(.workflows)
        .unseen(unless: !phone.workflows.isEmpty || phone.account.live)
    }
}

private struct WorkflowRow: View {
    let workflow: Workflow
    @Environment(Ways.self) private var ways

    var body: some View {
        Button { ways.go(.workflow(workflow.id)) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(workflow.title).type(.title).foregroundStyle(.ink)
                if let about = workflow.about, !about.isEmpty { Text(about).type(.body).foregroundStyle(.ink2) }
                InOneLine(steps: workflow.steps.flat)
                Text([Step].withYou(workflow.steps)).type(.small).foregroundStyle(.ink2)
                There(workflow.id)
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.edge).padding(.vertical, 14).accessibilityElement(children: .combine)
        }
        .buttonStyle(RowButton())
    }
}

/// A dot for what agents do, a ring where the person comes in
private struct InOneLine: View {
    let steps: [Step]
    var body: some View {
        Wrapped(gap: 5, lines: 5) {
            ForEach(steps.indices, id: \.self) { i in
                if steps[i].human == nil { Circle().fill(.rule).frame(width: 6, height: 6) } else { WithYou(size: 12) }
            }
        }
        .padding(.top, 6).padding(.bottom, 2).accessibilityHidden(true)
    }
}
private struct WithYou: View {
    let size: CGFloat
    var body: some View { Circle().strokeBorder(.you, lineWidth: 2).frame(width: size, height: size) }
}

/// One of them: what it is for, every step in order with where the person comes in, and Run, which goes to a new chat with it
struct WorkflowScreen: View {
    let id: String
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    var body: some View {
        let its = phone.whose(id), workflow = phone.workflows.first { $0.id == id }
        Paper {
            if let workflow {
                VStack(alignment: .leading, spacing: 12) {
                    Heading(workflow.title)
                    if let about = workflow.about, !about.isEmpty { Text(about).type(.body).foregroundStyle(.ink2) }
                    There(id)
                }
                .padding(.horizontal, Space.edge).padding(.top, 24)
                let flow = Flow(project: workflow.title, steps: workflow.steps)
                if let status = status(flow, Turn(state: .idle)) {
                    let yours = workflow.steps.flat.contains { $0.human != nil }
                    HStack(spacing: 14) {
                        if yours { WithYou(size: 14) }
                        Text([Step].withYou(workflow.steps)).type(.body).foregroundStyle(yours ? Color.youInk : .ink2)
                    }
                    .padding(.horizontal, Space.edge).padding(.top, 20)
                    StepRows(chat: "", flow: flow, status: status) { _ in }.padding(.vertical, 24)
                }
            } else if its.live { Nothing(W.oneMoment) }
        }
        .topBar(workflow?.title ?? "", shown: false)
        .foot {
            if phone.account.may, workflow != nil {
                Button(W.run) { ways.go(.run(id)) }.buttonStyle(MainButton(wide: true)).padding(.horizontal, Space.edge).asWideAsText()
            }
        }
        .watching(.workflows)
        .unseen(unless: workflow != nil, of: its)
    }
}
