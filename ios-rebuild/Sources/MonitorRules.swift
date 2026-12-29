import SwiftUI
import SwiftData

struct MonitorRule: Decodable {
    var mode = "always"
    var phrase = ""
    var pauseOnMatch = false
    var remaining = 0

    static let modes = ["always","changes","added","absent","retitled","contains","appears","disappears"]
    static func label(_ mode: String) -> String {
        switch mode {
        case "always": return "Every successful result"
        case "changes": return "Source list or title changed"
        case "added": return "New source URL"
        case "absent": return "Previous URL absent"
        case "retitled": return "Source title changed"
        case "contains": return "Result contains phrase"
        case "appears": return "Phrase newly present"
        case "disappears": return "Phrase no longer present"
        default: return mode
        }
    }
    var usesPhrase: Bool { ["contains","appears","disappears"].contains(mode) }
    var description: String {
        Self.label(mode) + (usesPhrase ? " • " + phrase : "") +
            (pauseOnMatch ? " • pause on match" : "") + (remaining > 0 ? " • \(remaining) runs left" : "")
    }
}

struct MonitorRuleEditor: View {
    let group, id, title, status, due: String
    let revision: Int
    @State var rule: MonitorRule
    @State private var confirm = false
    @State private var busy = false
    @State private var message = ""
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                Label("When results arrive",systemImage:"antenna.radiowaves.left.and.right").font(.headline)
                VStack(alignment:.leading,spacing:14) {
                    Text(title).font(.title2.bold())
                    Text(status + " · " + due).font(.footnote)
                    Picker("Flag results",selection:$rule.mode) {
                        ForEach(MonitorRule.modes,id:\.self) { mode in Text(MonitorRule.label(mode)).tag(mode) }
                    }
                    if rule.usesPhrase {
                        TextField("Public phrase only",text:$rule.phrase)
                        Text("The server stores this phrase and checks the saved answer and source titles, ignoring case. Never enter secrets.").font(.caption)
                    }
                    Toggle("Pause recurring job after a match",isOn:$rule.pauseOnMatch)
                    Stepper(rule.remaining == 0 ? "No run cap" : "Stop after \(rule.remaining) successes",value:$rule.remaining,in:0...90)
                }
                Label(rule.description,systemImage:"arrow.triangle.branch")
                    .padding().compassCard().fridayLens()
                Text("The server still performs scheduled lookups. Matching controls the review queue and existing agent push notifications. Change rules need a previous successful result. An absent URL does not establish that a page was deleted.")
                Button("Review rule") { confirm = true }.compassAction()
                    .disabled(rule.usesPhrase && !(2...80).contains(rule.phrase.trimmingCharacters(in:.whitespacesAndNewlines).count))
                if busy { ProgressView() }
                if !message.isEmpty { Text(message) }
            }.padding()
            }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
            .pageIdentity("MonitorRuleEditor").navigationTitle("Monitor rule")
            .toolbar { Button("Cancel") { dismiss() }.disabled(busy) }
            .interactiveDismissDisabled(busy)
            .onChange(of:backend.baseURL) { _,_ in dismiss() }
            .confirmationDialog("Apply to “" + title + "”? " + rule.description,isPresented:$confirm,titleVisibility:.visible) {
                Button("Save on server") { Task { await save() } }
            }
        }
    }

    private func save() async {
        struct Receipt: Decodable { let id: String; let revision: Int }
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let body: [String:Any] = ["id":id, "revision":revision, "expectedStatus":status, "expectedDue":due,
            "mode":rule.mode,"phrase":rule.usesPhrase ? rule.phrase : "","pauseOnMatch":rule.pauseOnMatch,
            "remaining":rule.remaining,"confirm":group == "agents" ? "UPDATE PUBLIC AGENT" : "UPDATE PUBLIC SCHEDULE"]
        do {
            let receipt: Receipt = try await backend.post("/" + group + "/monitor",body:body)
            guard receipt.id == id, receipt.revision > revision else { throw URLError(.badServerResponse) }
            dismiss()
        } catch { message = error.localizedDescription }
    }
}

struct MonitorFollowUp: View {
    let title, runID, answer, at: String
    @Environment(\.modelContext) private var context
    @State private var due = Date().addingTimeInterval(86400)
    @State private var result = ""
    var body: some View {
        DisclosureGroup("Create local follow-up") {
            Text("Task • Review report: " + String(title.prefix(100)))
            DatePicker("Due",selection:$due,in:Date.now...)
            Button("Save review task") { save(task:true) }.buttonStyle(.borderless)
            Button("Save result to Studio") { save(task:false) }.buttonStyle(.borderless)
            if !result.isEmpty { Text(result).font(.caption) }
        }
    }

    private func save(task: Bool) {
        guard let id = UUID(uuidString:runID) else { result = "Unsupported report ID."; return }
        let db = ModelContext(context.container)
        do {
            if task {
                let existing = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.id == id }))
                guard existing.isEmpty else { result = "This report already has a task."; return }
                db.insert(CompassTask(id:id,title:"Review report: " + String(title.prefix(100)),dueDate:due))
            } else {
                let key = "monitor:" + id.uuidString
                let entries = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key }))
                guard entries.isEmpty else { result = "Already saved in Studio."; return }
                let row = DailyRecord("Draft",title + "\n" + at + "\n\n" + answer,0)
                row.sourceID = key
                db.insert(row)
            }
            try db.save()
            result = task ? "Added to Tasks." : "Saved to Studio."
        } catch { result = error.localizedDescription }
    }
}
