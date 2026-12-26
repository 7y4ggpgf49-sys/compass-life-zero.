import SwiftUI
import SwiftData

struct ProfileInterview: View {
    static let name = "What should I call you?"
    private let questions = [
        name, "What does your usual workweek look like?", "How do you prefer to communicate?",
        "Which reminders help you?", "What income and expenses are you tracking?",
        "What financial goal matters most?", "What health and fitness goals do you have?",
        "Which daily habits are you building?", "What are your long-term goals?",
        "Which projects are active?", "Who is important to you?", "What would you like to automate?",
        "How should Compass sound?", "What should stay private?"
    ]
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]
    @State private var selection: Question?
    private struct Question: Identifiable { let id: String }

    var body: some View {
        List {
            NavigationLink { GuidedInterview(prompts:questions) } label: {
                VStack(alignment:.leading,spacing:8) {
                    Label("Interview with Friday",systemImage:"sparkles").font(.headline)
                    let completed = questions.filter { q in memories.contains { $0.title == q } }.count
                    ProgressView(value:Double(completed),total:Double(questions.count))
                    Text("\(completed) of \(questions.count) answers saved").font(.caption)
                }.padding(.vertical,10)
            }
            Text("Skip any question. Answers are saved as memories and can be shared through encrypted sync or chat when you opt in. Delete them in Memory. Answers do not grant permissions or change settings.")
            ForEach(questions, id: \.self) { prompt in
                Button { selection = Question(id: prompt) } label: {
                    VStack(alignment: .leading) {
                        Text(prompt)
                        if let item = memories.first(where: { $0.title == prompt }) {
                            Text(item.content).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
            NavigationLink("Manage memories") { NativeMemoryScreen() }
        }
        .navigationTitle("Your profile")
        .sheet(item: $selection) { question in
            AddNativeMemorySheet(original: memories.first { $0.title == question.id }, prompt: question.id)
        }
    }
}

private struct GuidedInterview: View {
    let prompts: [String]
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.modelContext) private var db
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var records: [CompassMemory]
    @State private var index = 0
    @State private var answer = ""
    @State private var coaching = ""
    @State private var issue = ""
    @State private var request: Task<Void, Never>?
    @State private var consent = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:22) {
                ProgressView(value:Double(index),total:Double(prompts.count)).tint(Atlas.gold)
                if index < prompts.count {
                    let question = prompts[index]
                    Text("FRIDAY   /   \(index + 1) OF \(prompts.count)").font(.caption.monospaced()).foregroundStyle(Atlas.gold)
                    Text(question).font(.system(.title,design:.serif))
                    TextField("Your answer",text:$answer,axis:.vertical).focused($focused).lineLimit(3...8)
                        .padding().background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:18))
                    if backend.isConfigured {
                        Button("Ask Friday a follow-up",systemImage:"sparkles") { focused = false; consent = true }
                            .disabled(answer.isEmpty || request != nil || answer.utf16.count > 1400)
                        Text("Only if you approve, this prompt and answer go to the connected AI.").font(.caption).foregroundStyle(.secondary)
                    }
                    if request != nil { ProgressView() }
                    if !coaching.isEmpty { Text(coaching).textSelection(.enabled) }
                    if !issue.isEmpty { Text(issue).foregroundStyle(.orange) }
                    HStack {
                        Button("Skip") { advance() }
                        Spacer()
                        Button("Save and continue") { save(question) }
                            .buttonStyle(.borderedProminent).foregroundStyle(.black)
                            .disabled(answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                    Text("Saved answers appear in Memory. Skip leaves any previous answer intact.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("Interview complete").font(.title)
                    Button("Return to profile") { dismiss() }
                }
            }.padding(22)
        }.background(Color.black)
        .scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("Done") { focused = false } } }
        .onAppear { loadAnswer() }
        .onDisappear { request?.cancel() }
        .confirmationDialog("Send this question and answer to your connected AI?",isPresented:$consent,titleVisibility:.visible) {
            Button("Send for one follow-up") { ask() }
        }
    }
    private func loadAnswer() {
        guard index < prompts.count else { return }
        answer = records.first { $0.title == prompts[index] }?.content ?? ""
    }
    private func advance() {
        request?.cancel()
        request = nil
        focused = false
        issue = ""
        coaching = ""
        index += 1
        loadAnswer()
    }
    private func save(_ prompt: String) {
        let value = answer.trimmingCharacters(in:.whitespacesAndNewlines)
        if let previous = records.first(where:{ $0.title == prompt }) {
            previous.content = value
            previous.updatedAt = .now
        } else { db.insert(CompassMemory(title:prompt,content:value)) }
        do { try db.save(); advance() }
        catch { db.rollback(); issue = error.localizedDescription }
    }
    private func ask() {
        guard index < prompts.count else { return }
        let prompt = "Ask one brief, optional follow-up to clarify this profile answer. Never request secrets. Question: " + prompts[index] + "\nAnswer: " + answer
        coaching = ""
        issue = ""
        request = Task {
            defer { if !Task.isCancelled { request = nil } }
            do {
                let response = try await backend.ask(prompt,history:[])
                if !Task.isCancelled { coaching = response }
            } catch { if !Task.isCancelled { issue = error.localizedDescription } }
        }
    }
}
