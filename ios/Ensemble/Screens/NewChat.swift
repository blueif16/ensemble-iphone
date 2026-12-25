import SwiftUI

/// A new chat: one says what it is about, and it starts. Which agent does it, on which computer and in which project is picked in passing, and a workflow
/// is one way to begin.
struct NewChatScreen: View {
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways
    @Environment(\.dynamicTypeSize) private var text
    /// The computer that was picked, or that this was opened from
    @State private var on: Computer?
    /// Without a choice, where the chat begins: a computer that is on, the same one for as long as it is
    @State private var open: Computer?
    @State private var project: String?
    /// The workflow it runs
    @State private var picked: String?
    /// The agent that is chosen; without one it is that computer's default agent
    @State private var agent: String?
    @State private var draft = Draft()
    @State private var sent: Entry?
    @State private var saying = Saying()
    @FocusState private var writes: Bool

    /// `project`: it was opened from there. `run`: a workflow's own page comes here with it
    init(project: String? = nil, run: String? = nil) {
        _project = State(initialValue: project)
        _picked = State(initialValue: run)
        own = run ?? "new"
    }

    /// What is written and added here is kept under this: for a workflow it is what that one is to do, and never stands in another's
    private let own: String
    private var kept: String { "draft:\(own)" }
    /// Its photos and files, as in `Parcels`
    private var added: String { "with:\(own)" }

    private var at: Computer { on ?? (open?.live == true ? open! : phone.any) }

    var body: some View {
        let its = at, flows = phone.workflows(of: its)
        Paper {
            if !phone.account.may { Text(W.onlyLook).type(.body).foregroundStyle(.ink2).padding(.horizontal, Space.edge).padding(.top, 20) } else if let sent {
                OnItsWay(entry: phone.outbox.list.first { $0.id == sent.id } ?? sent, back: takeBack)
            } else {
                Writes(draft: draft, kept: kept, prompt: picked == nil ? W.ask : W.aboutWhat, writes: $writes)
                ChosenFiles(draft: added, computer: its, large: true).padding(.top, 16)
                // Large letters need the page's room: there the choices are a part of it, and only what is pressed stays at its foot
                if text.isAccessibilitySize, picked == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        if phone.computers.count > 1 { computer(its) }
                        who(its)
                        place(its)
                    }
                    .padding(.horizontal, Space.edge).padding(.top, 16)
                }
                if picked == nil, !phone.workflows.isEmpty, phone.parcels.of(added).isEmpty { Starts(draft: draft, flows: flows) }
            }
        }
        .topBar(phone.workflows.first { $0.id == picked }?.title ?? W.newChat)
        .foot { if phone.account.may, sent == nil { picks(its) } }
        .watching(.chats, .machine, .projects, .workflows)
        .onAppear {
            if on == nil, let from = project ?? picked { on = phone.whose(from) }
            draft.words = phone.keep[typed: kept]?.string ?? ""
            ways.begins = at
            writes = phone.account.may && !ways.speaks
            saying.writes { [draft] in draft.words } write: { [draft] in draft.words = $0 } keep: { [phone, kept] in phone.keep[typed: kept] = .string($0) }
            saying.keepsRunningAny()
        }
        // The keyboard goes once no finger is on the button, which would move away under it
        .onChange(of: saying.stays) { if saying.stays { writes = false } }
        .speaks(saying, hold: W.holdHere) { writes = true }
        .beginsSpeaking(saying) { writes = phone.account.may }
        .onChange(of: its.id, initial: true) { (open, ways.begins) = (its, its) }
        // It isn't one of the person's any more
        .onChange(of: on?.listed) { if on?.listed == false { (on, agent, project, picked) = (nil, nil, nil, nil) } }
        .onChange(of: flows.map(\.id)) { if let one = picked, !$1.isEmpty, !$1.contains(one) { picked = nil } }
        // It has begun: the new chat takes this page's place, so back leads to where the person came from
        .task(id: sent?.id) {
            guard let entry = sent, case .success(let ok)? = await phone.outbox.came(entry), !Task.isCancelled else { return }
            if let chat = ok["chat"]?.string { ways.instead(.chat(chat)) } else { sent = nil }
        }
    }

    // ---------- what is picked, and the button that starts it ----------

    private func picks(_ its: Computer) -> some View {
        let speaks = saying.can && (draft.said.isEmpty || saying.now != nil), hasFiles = !phone.parcels.of(added).isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            if saying.says(hold: W.holdHere) != nil { SayLine(saying: saying, hold: W.holdHere).padding(.horizontal, -Space.float).transition(.opacity) }
            // A workflow is on its computer, brings its agents and starts a project of its own
            let chooses = picked == nil && !text.isAccessibilitySize
            if chooses, phone.computers.count > 1 { computer(its).givesWay(to: saying) }
            HStack(alignment: .bottom, spacing: 6) {
                if !phone.parcels.isOff { AddFiles(draft: added, computer: its, washed: true).givesWay(to: saying).layoutPriority(2) }
                if chooses {
                    // On a narrow phone their letters are a little smaller, and where that isn't enough the agent is its mark alone
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { who(its); place(its) }
                        HStack(spacing: 6) { who(its, .small); place(its, .small) }
                        HStack(spacing: 6) { who(its, tight: true); place(its) }
                    }
                    .givesWay(to: saying).layoutPriority(1)
                }
                Spacer(minLength: 0)
                if speaks { SayButton(saying, .box).layoutPriority(2).transition(.opacity) }
                // "Run" stays beside it until there is something to run, so one sees what comes of this
                if !speaks || picked != nil || hasFiles { Begins(can: canStart(its), runs: picked != nil) { saying.then(start) }.disabled(saying.holdsBack).givesWay(to: saying).layoutPriority(2).transition(.opacity) }
            }
            .overlay(alignment: .bottomLeading) { if saying.stays { SayCancel(saying: saying).padding(.leading, 8) } }
        }
        .animation(.ease, value: speaks).animation(.ease, value: saying.says(hold: W.holdHere) != nil)
        // The page is closed where the choices begin
        .padding(.horizontal, Space.float).padding(.top, 12).asWideAsText().dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func computer(_ its: Computer) -> some View {
        let live = phone.computers.filter { $0.live || $0 === its }
        return Chosen(W.yourComputer, its.name) { FixedIcon(.computer, 20).foregroundStyle(.ink3) } choices: {
            ForEach(its.live ? live : phone.computers) { c in
                Button {
                    if c !== its { (agent, project) = (nil, nil) } // it has its own
                    on = c
                } label: { MenuWords(c.name, on: c === its) }
            }
        }
    }

    @ViewBuilder private func who(_ its: Computer, _ letters: Kind = .body, tight: Bool = false) -> some View {
        let agents = phone.agents(of: its), mine = agents.first { $0.id == agent }
        if !agents.isEmpty {
            // Where it runs is said in the menu
            Chosen(W.agent, mine?.label ?? W.defaultAgent, short: tight ? "" : mine?.label.components(separatedBy: " · ").first, letters) { Logo(mine?.label) } choices: {
                Button { agent = nil } label: { MenuWords(W.defaultAgent, on: mine == nil) }
                ForEach(agents) { a in Button { (on, agent) = (its, a.id) } label: { MenuWords(a.label, on: agent == a.id) } }
            }
        }
    }

    @ViewBuilder private func place(_ its: Computer, _ letters: Kind = .body) -> some View {
        let projects = phone.projects(of: its), named = (projects + phone.projects).first { $0.id == project }?.title
        if !projects.isEmpty || project != nil {
            // By its name where any list has it; never "On its own" while one is sent
            Chosen(W.project, project == nil ? W.alone : named ?? W.project, letters) { FixedIcon(.folder, 20).foregroundStyle(.ink3) } choices: {
                Button { project = nil } label: { MenuWords(W.alone, on: project == nil) }
                ForEach(projects) { p in Button { (on, project) = (its, p.id) } label: { MenuWords(p.title, on: project == p.id) } }
            }
        }
    }

    /// Photos can say it all to an agent, but not to a workflow
    private func canStart(_ its: Computer) -> Bool {
        !(draft.said.isEmpty && (picked != nil || phone.parcels.of(added).isEmpty)) && phone.parcels.objects(added, for: its) == nil
    }

    private func start() {
        let said = draft.said, its = at
        guard canStart(its), sent == nil else { return }
        if let picked {
            let with: JSON = ["workflow": .string(picked), "words": .string(said)]
            sent = phone.outbox.put("workflow.run", with, files: phone.parcels.take(added, for: phone.whose(command: with)))
        } else {
            var with: JSON = ["words": .string(said)]
            if let project { with["project"] = .string(project) }
            if let agent, phone.agents(of: its).contains(where: { $0.id == agent }) { with["agent"] = .string(agent) }
            let files = phone.parcels.take(added, for: its)
            sent = phone.outbox.put("chat.new", with, of: its, said: said.isEmpty ? W.n(files.count, "file") : nil, files: files)
        }
        draft.words = ""
        phone.keep[typed: kept] = nil
    }

    private func takeBack() {
        guard let entry = sent else { return }
        if let files = entry.files { phone.parcels.again(files, in: added) }
        phone.outbox.drop(entry.id)
        draft.again(entry.with["words"]?.string ?? "")
        phone.keep[typed: kept] = .string(draft.words)
        sent = nil
        Task { writes = true } // the field is there only then
    }
}

/// What it is about, in the letters of a title. It is kept on the phone with every letter
private struct Writes: View {
    @Bindable var draft: Draft
    let kept: String
    let prompt: String
    var writes: FocusState<Bool>.Binding
    @Environment(Phone.self) private var phone

    var body: some View {
        TextField(prompt, text: $draft.words, prompt: Text(prompt).foregroundStyle(.ink3), axis: .vertical)
            .textFieldStyle(.plain).lineLimit(1...6).type(.title).foregroundStyle(.ink).tint(.you).focused(writes)
            .padding(.horizontal, Space.edge).padding(.top, 20)
            .onChange(of: draft.words) { phone.keep[typed: kept] = draft.words.isEmpty ? nil : .string(draft.words) }
    }
}

/// What was written, until its computer has taken it
private struct OnItsWay: View {
    let entry: Entry
    let back: () -> Void
    @Environment(Phone.self) private var phone

    var body: some View {
        let bad = phone.outbox.isBad(entry)
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.wrote).type(.title).foregroundStyle(.ink)
            if let files = entry.files { SentFiles(ids: files) }
            Text(phone.outbox.says(entry)).type(.small).foregroundStyle(bad ? Color.fail : .ink2)
            if bad || phone.outbox.isHere(entry) { Button(W.takeBack, action: back).buttonStyle(LinkButton()) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Space.edge).padding(.vertical, 20)
        .sensoryFeedback(.error, trigger: bad) { $1 }
    }
}

/// The workflows to begin with, while nothing is written: the ones that are pinned first
private struct Starts: View {
    let draft: Draft
    let flows: [Workflow]
    @Environment(Ways.self) private var ways

    var body: some View {
        if draft.said.isEmpty {
            GroupHead(W.workflowsHint).padding(.top, 8)
            ForEach((flows.filter(\.pinned) + flows.filter { !$0.pinned }).prefix(3)) { flow in
                Button { ways.go(.workflow(flow.id)) } label: { ListRow(flow.title, flow.about, lines: 6) }.buttonStyle(RowButton())
            }
            Button { ways.go(.workflows) } label: {
                Text(W.allWorkflows).type(.body).underline(color: .rule).foregroundStyle(.ink).padding(.horizontal, Space.edge).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            }
            .buttonStyle(RowButton()).padding(.bottom, 24)
        }
    }
}

/// Something that is picked, as what it is now; a press shows what else there is. `short`: its words here, where the menu's say more, or empty for its icon alone
private struct Chosen<Icon: View, Choices: View>: View {
    private let label: String
    private let words: String
    private let short: String?
    private let letters: Kind
    private let icon: Icon
    private let choices: Choices
    @Environment(\.dynamicTypeSize) private var text
    init(_ label: String, _ words: String, short: String? = nil, _ letters: Kind = .body, @ViewBuilder icon: () -> Icon, @ViewBuilder choices: () -> Choices) {
        (self.label, self.words, self.short, self.letters, self.icon, self.choices) = (label, words, short, letters, icon(), choices())
    }

    var body: some View {
        Menu { choices } label: {
            HStack(spacing: 7) {
                icon
                if short != "" { Text(short ?? words).type(letters).lineLimit(text.lines(1)).multilineTextAlignment(.leading) }
            }
            .foregroundStyle(.ink).padding(.leading, 11).padding(.trailing, short == "" ? 11 : 14).padding(.vertical, 8).frame(minHeight: Size.touch)
            .washed(in: .rect(cornerRadius: Size.touch / 2, style: .continuous)).contentShape(.rect)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).accessibilityLabel(label).accessibilityValue(words)
    }
}

/// One of a menu's choices, with the system's tick at the one that is on
private struct MenuWords: View {
    let words: String
    let on: Bool
    init(_ words: String, on: Bool) { (self.words, self.on) = (words, on) }
    var body: some View { if on { Label(words, systemImage: "checkmark") } else { Text(words) } }
}

/// The button that sends what is written, or runs the workflow with it
private struct Begins: View {
    let can: Bool
    let runs: Bool
    let act: () -> Void

    var body: some View {
        Group {
            if runs { Button(W.run, action: act).buttonStyle(MainButton(low: true)) } else {
                Button(action: act) { FixedIcon(.up) }.buttonStyle(SendButton()).accessibilityLabel(W.start)
            }
        }
        .disabled(!can).keyboardShortcut(.return, modifiers: .command)
    }
}

/// What stands in the message box's place on a phone that may only look
struct OnlyLook: View {
    var body: some View {
        Text(W.onlyLook).type(.small).foregroundStyle(.ink2).multilineTextAlignment(.center).padding(.horizontal, Space.edge).padding(.vertical, 8).frame(maxWidth: .infinity)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // the page stays to be read
    }
}
