import SwiftUI

/// What an agent asks, in its chat and on the Inbox's first card: a question, several that belong together, or whether it may do something (`may`).
/// `from`: whose it is, where the page doesn't say so; it leads to the chat, to read what the question is about. The ground and the edges are given by whoever shows it.
struct Asking: View {
    private let question: Question
    private let chat: String
    private let may: Bool
    private let from: String?
    private let sent: () -> Void
    @Environment(Phone.self) private var phone
    @Environment(Ways.self) private var ways

    init(_ question: Question, chat: String, may: Bool, from: String? = nil, sent: @escaping () -> Void) {
        (self.question, self.chat, self.may, self.from, self.sent) = (question, chat, may, from, sent)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.card) {
            if let from {
                Button { ways.go(.chat(chat)) } label: {
                    HStack(spacing: 4) { Text(from).type(.small).multilineTextAlignment(.leading); FixedIcon(.right, 16) }
                        .foregroundStyle(.ink2).padding(.vertical, 12).contentShape(.rect)
                }
                // A finger has its room, and the line stays where it is
                .buttonStyle(.plain).padding(.vertical, -12).accessibilityHint(W.openChat)
            }
            // Some agents ask in a whole paragraph, which would fill the phone in the large letters
            Heading(question.words, question.words.count > 120 ? .head : .title).padding(.bottom, Space.card)
            if let detail = question.detail, !detail.isEmpty { Detail(words: detail).padding(.bottom, Space.card) }
            // A phone that may only look can still open the chat and read the whole command
            Group {
                if may { MayIt(question: question, chat: chat, sent: sent) } else { AnswerIt(question, chat: chat, writes: from != nil || !question.inBox || phone.chat(chat).several, phone: phone, sent: sent) }
            }
            .disabled(!phone.account.may)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain).accessibilityLabel(may ? W.permission : W.question)
    }
}

/// What the person has given as an answer so far. Words of their own count instead of a choice
nonisolated struct Given: Codable, Equatable {
    var words = "", choices: [String] = []
    var said: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isThere: Bool { !said.isEmpty || !choices.isEmpty }
}

nonisolated extension Question {
    var all: [Question] { [self] + more }
    var ownWords: Bool { own_words || choices.isEmpty }
    /// An own answer is typed in the chat's message box: to one question alone, and never a secret, which is kept nowhere
    var inBox: Bool { ownWords && more.isEmpty && !secret }
    /// What there is to read before it is answered. All else of it can change while it stands
    var asked: Question {
        var its = self
        (its.title, its.workflow, its.at) = (nil, nil, nil)
        return its
    }

    /// The command that answers it, by each question's id
    func answer(_ given: [String: Given], in chat: String) -> JSON {
        let got = all.map { given[$0.id] ?? Given() }
        var command: JSON = ["chat": .string(chat), "request": .string(id)]
        if all.count > 1 || several {
            command["answers"] = .object(Dictionary(uniqueKeysWithValues: zip(all, got).map { q, g in (q.id, .list(g.said.isEmpty ? g.choices.map(JSON.string) : [.string(g.said)])) }))
        } else if !got[0].said.isEmpty { command["words"] = .string(got[0].said) } else { command["choice"] = .string(got[0].choices[0]) }
        return command
    }
    /// What was given in a command that `answer` made
    func given(_ command: JSON) -> [String: Given] {
        if let words = command["words"]?.string { return [id: Given(words: words)] }
        if let choice = command["choice"]?.string { return [id: Given(choices: [choice])] }
        return Dictionary(uniqueKeysWithValues: all.map { q in
            let its = command["answers"]?[q.id]?.list?.compactMap(\.string) ?? []
            return (q.id, its.allSatisfy { c in q.choices.contains { $0.id == c } } ? Given(choices: its) : Given(words: its[0]))
        })
    }
    /// The same as it is read, a line for each
    func said(_ given: [String: Given]) -> String {
        all.map { q in
            let g = given[q.id] ?? Given()
            return g.said.isEmpty ? g.choices.compactMap { c in q.choices.first { $0.id == c }?.label }.joined(separator: ", ") : g.said
        }
        .joined(separator: "\n")
    }
}

extension Phone {
    /// The answer goes out, and what was half given is no longer kept
    func answer(_ question: Question, _ given: [String: Given], in chat: String) {
        outbox.put("chat.answer", question.answer(given, in: chat), said: question.said(given))
        keep[typed: "answer:\(question.id)"] = nil
    }
}

/// One press answers: the first is what the agent hopes for
private struct MayIt: View {
    let question: Question
    let chat: String
    let sent: () -> Void
    @Environment(Phone.self) private var phone

    var body: some View {
        VStack(spacing: Space.card) {
            ForEach(question.choices.indices, id: \.self) { i in
                let one = question.choices[i]
                if i == 0 { Button(one.label) { give(one) }.buttonStyle(MainButton(wide: true)) } else { Button(one.label) { give(one) }.buttonStyle(TintedButton(wide: true)) }
            }
        }
        .onceRead(question.asked)
    }

    private func give(_ one: Choice) {
        phone.answer(question, [question.id: Given(choices: [one.id])], in: chat)
        sent()
    }
}

/// The choices and the button that sends them. A half-given answer is kept on the phone, except a secret, which is sent once and stays nowhere.
private struct AnswerIt: View {
    private let question: Question
    private let chat: String
    private let writes: Bool
    private let phone: Phone
    private let sent: () -> Void
    private let secret: Bool
    @State private var given: [String: Given]
    @State private var trouble: String?
    @State private var going = false

    /// `writes`: own words are typed here, and not in the message box under it
    init(_ question: Question, chat: String, writes: Bool, phone: Phone, sent: @escaping () -> Void) {
        (self.question, self.chat, self.phone, self.sent) = (question, chat, phone, sent)
        secret = question.all.contains(where: \.secret)
        var had = secret ? [:] : phone.keep[typed: "answer:\(question.id)"]?.decoded(as: [String: Given].self) ?? [:]
        for q in question.all { had[q.id, default: Given()].choices.removeAll { c in !q.choices.contains { $0.id == c } } }
        // What was begun in the Inbox goes on here
        self.writes = writes || had[question.id]?.said.isEmpty == false
        _given = State(initialValue: had)
    }

    var body: some View {
        let all = question.all, ready = all.allSatisfy { given[$0.id]?.isThere == true }
        VStack(alignment: .leading, spacing: Space.card) {
            ForEach(all.indices, id: \.self) { i in
                if i > 0 { Heading(all[i].words, .head).padding(.top, Space.float) }
                Part(question: all[i], writes: writes, given: Binding { given[all[i].id] ?? Given() } set: { given[all[i].id] = $0 })
            }
            if ready { Button(going ? W.sending : W.submit, action: submit).buttonStyle(MainButton(wide: true)).disabled(going).transition(.opacity) }
            if let trouble { Text(trouble).type(.small).foregroundStyle(.fail) }
        }
        .animation(.ease, value: ready)
        .onceRead(question.asked)
        .onChange(of: given) { if !secret { phone.keep[typed: "answer:\(question.id)"] = JSON(encoding: given.mapValues { Given(words: $0.said, choices: $0.choices) }) } }
    }

    private func submit() {
        guard secret else {
            phone.answer(question, given, in: chat)
            return sent()
        }
        going = true
        Task {
            do {
                _ = try await phone.ask("chat.answer", question.answer(given, in: chat))
                (given, trouble) = ([:], nil)
                sent()
            } catch {
                let why = error as? Refused
                trouble = why?.code == "away" || why?.code == "lost" ? W.permissionNeeds(phone.whose(chat).called) : why.flatMap { $0.words.isEmpty ? nil : $0.words } ?? W.failed
            }
            going = false
        }
    }
}

// One question's choices and the person's own words
private struct Part: View {
    let question: Question
    let writes: Bool
    @Binding var given: Given
    @Environment(Phone.self) private var phone
    @FocusState private var writing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.card) {
            if question.several { Text(W.several).type(.small).foregroundStyle(.ink2) }
            ForEach(question.choices) { one in
                Button { pick(one.id) } label: { AnswerRow(one.label, about: one.about, picked: given.said.isEmpty && given.choices.contains(one.id)) }.buttonStyle(CardButton())
            }
            if writes, question.ownWords { own }
            if question.secret { Text(W.secret).type(.small).foregroundStyle(.ink2) }
        }
        .sensoryFeedback(.selection, trigger: given.choices)
    }

    private func pick(_ id: String) {
        if !question.several { given.choices = [id] } else if given.choices.contains(id) { given.choices.removeAll { $0 == id } } else { given.choices.append(id) }
        given.words = ""
        writing = false
    }

    // As large as a choice, and marked like one when there is something in it
    private var own: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.picture, style: .continuous), prompt = question.choices.isEmpty ? W.answer : W.ownAnswer
        return Group {
            if question.secret {
                SecureField(question.words, text: $given.words, prompt: Text(prompt).foregroundStyle(.ink3)).textFieldStyle(.plain).type(.body).foregroundStyle(.ink).tint(.you).padding(.vertical, 8)
            } else { MessageField(prompt, text: $given.words, label: W.ownAnswer) }
        }
        .focused($writing).padding(.horizontal, 20).padding(.vertical, 8).frame(minHeight: 56).washed(in: shape)
        .overlay { if !given.said.isEmpty { shape.strokeBorder(.youInk, lineWidth: 2) } }.contentShape(shape).onTapGesture { writing = true }
        // Writing in it answers nothing yet, and the keyboard moves it: what holds the buttons back for a moment would take the keyboard away again
        .environment(\.isEnabled, phone.account.may)
    }
}

// The command itself, whole; a long one scrolls
private struct Detail: View {
    let words: String
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            Text(verbatim: words).font(.code).foregroundStyle(.ink).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.inside).padding(.vertical, Space.beside).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize).frame(height: min(max(height, Size.touch), 160)).washed(in: .rect(cornerRadius: Radius.cell, style: .continuous))
    }
}
