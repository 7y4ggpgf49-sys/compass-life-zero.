import SwiftUI

struct AutomationControls: View {
    private struct Queue: Decodable {
        let jobs: [Job]
        let enabled: Bool
    }
    private struct Job: Decodable, Identifiable {
        struct Run: Decodable {
            let at, answer: String
            let ok: Bool
            let notification, runID, matchMode, reviewedAt: String?
            let matched: Bool?
        }
        let id, status, due, `repeat`: String
        let question, input, kind: String?
        let attempts, ruleRevision: Int?
        let rule: MonitorRule?
        let runs: [Run]
        var title: String { question ?? input ?? "Public lookup" }
        var actions: [String] {
            switch status {
            case "queued": return ["pause","reschedule","cancel"]
            case "paused": return ["resume","reschedule","cancel"]
            case "running": return ["cancel"]
            case "failed": return ["retry","remove"]
            case "complete","cancelled": return ["remove"]
            default: return []
            }
        }
    }
    private struct Change: Identifiable {
        let id = UUID()
        let job: Job
        let action: String
        let group: String
        let time: Date
        var label: String {
            switch action {
            case "remove": return "Erase server history for “" + job.title + "”?"
            case "reschedule": return "Move “" + job.title + "” to " + time.formatted() + "?"
            case "resume": return "Resume “" + job.title + "”? An overdue job can run immediately."
            case "cancel": return "Cancel “" + job.title + "”? An in-flight request may finish but its output will be discarded."
            default: return action.capitalized + " “" + job.title + "”?"
            }
        }
    }
    private struct Receipt: Decodable {
        let id: String?
        let cancelled, removed: Bool?
    }

    @EnvironmentObject private var backend: CompassBackend
    @AppStorage("saved.AutomationControls.group") private var group = "agents"
    @State private var jobs: [Job] = []
    @State private var selection = "All"
    @State private var editing: Job?
    @State private var unread = false
    @State private var search = ""
    @State private var status = ""
    @State private var busy = false
    @State private var pending: Change?
    @State private var time = Date().addingTimeInterval(3600)
    private var visible: [Job] {
        jobs.filter { job in
            let matches = search.isEmpty || job.title.localizedCaseInsensitiveContains(search) ||
                job.runs.contains { $0.answer.localizedCaseInsensitiveContains(search) }
            if unread && !job.runs.contains(where: { $0.matched == true && $0.reviewedAt == nil }) { return false }
            return matches && (selection == "All" || selection.lowercased() == job.status)
        }.sorted { $0.due < $1.due }
    }

    var body: some View {
        CompassList {
            if !jobs.isEmpty {
                let groups = Dictionary(grouping:jobs,by:\.status)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(groups.keys.sorted(),id:\.self) { key in
                            VStack(alignment:.leading) {
                                Text(String(groups[key]?.count ?? 0)).font(.title2.bold())
                                Text(key.capitalized).font(.caption)
                            }.padding().compassCard().accessibilityElement(children:.combine)
                        }
                    }
                }
            }
            Section {
                Picker("Queue",selection:$group) {
                    Text("Agents").tag("agents")
                    Text("Research").tag("research")
                }.pickerStyle(.segmented)
                Picker("Status",selection:$selection) {
                    ForEach(["All","Queued","Running","Paused","Failed","Complete","Cancelled"],id:\.self) { Text($0) }
                }
                Toggle("Only jobs with unread matches",isOn:$unread)
                Button("Refresh queue") { Task { await load(nil) } }
                Text(status).font(.caption)
                if busy { ProgressView() }
            } footer: {
                Text("Times from the server use UTC. Recent attempts include retries. Quota exhaustion defers work to the next UTC day. Pause and move require the updated backend.")
            }
            ForEach(visible) { job in
                Section(job.title) {
                    Text([job.kind ?? "research",job.repeat,job.status].joined(separator:" • "))
                    Text("Scheduled time • " + job.due).font(.caption)
                    if let attempts = job.attempts { Text("Current attempt count • \(attempts)") }
                    Text((job.rule ?? MonitorRule()).description).font(.caption)
                    if ["queued","paused"].contains(job.status) {
                        Button("Edit monitor rule") { editing = job }
                    }
                    DisclosureGroup("Recent history • \(job.runs.count)") {
                        ForEach(job.runs.reversed(), id:\.at) { run in
                            VStack(alignment:.leading) {
                                Text((run.ok ? "Success" : "Failed") + " • " + run.at)
                                Text(verbatim:run.answer).textSelection(.enabled)
                                if run.ok { ShareLink("Export report",item:run.answer) }
                                if run.matched == true, let runID = run.runID {
                                    Text("Match • " + MonitorRule.label(run.matchMode ?? "always")).font(.caption.bold())
                                    if let reviewed = run.reviewedAt { Text("Reviewed " + reviewed).font(.caption) }
                                    else {
                                        Button("Mark reviewed on server") {
                                            Task { await mark(job.id, runID) }
                                        }.buttonStyle(.borderless)
                                    }
                                    MonitorFollowUp(title:job.title,runID:runID,answer:run.answer,at:run.at)
                                }
                                if let receipt = run.notification { Text("Notification • " + receipt) }
                            }
                        }
                        if !job.runs.isEmpty {
                            ShareLink(item: ([job.title] + job.runs.map { $0.at + "\n" + $0.answer }).joined(separator:"\n\n"))
                        }
                    }
                    if job.actions.contains("reschedule") {
                        DatePicker("Proposed new time",selection:$time,in:Date.now...Date.now.addingTimeInterval(31*86400))
                    }
                    ForEach(job.actions,id:\.self) { action in
                        Button(action == "remove" ? "Remove server history" : action.capitalized,
                               role: ["cancel","remove"].contains(action) ? .destructive : nil) {
                            pending = Change(job:job,action:action,group:group,time:time)
                        }
                    }
                }
            }
        }.pageIdentity("AutomationControls").navigationTitle("Manage schedules")
        .disabled(busy)
        .searchable(text:$search,prompt:"Find a topic or run")
        .orbitSheet(item:$editing,onDismiss:{ Task { await load(nil) } }) { job in
            MonitorRuleEditor(group:group,id:job.id,title:job.title,status:job.status,due:job.due,
                              revision:job.ruleRevision ?? 0,rule:job.rule ?? MonitorRule())
        }
        .task(id:group) { jobs = []; selection = "All"; pending = nil; await load(nil) }
        .onChange(of:backend.baseURL) { _,_ in jobs = []; pending = nil; status = "" }
        .confirmationDialog(pending?.label ?? "",isPresented:Binding(get:{pending != nil},set:{if !$0 { pending = nil }}),
                            titleVisibility:.visible,presenting:pending) { change in
            Button("Confirm " + change.action) { Task { await load(change) } }
        }
    }

    private func mark(_ id: String, _ run: String) async {
        guard !busy else { return }
        busy = true
        do {
            let receipt: Receipt = try await backend.post("/" + group + "/reviewed",
                body:["id":id,"runID":run,"confirm":"MARK REPORT REVIEWED"])
            guard receipt.id == id else { throw URLError(.badServerResponse) }
            busy = false
            await load(nil)
        } catch { busy = false; status = error.localizedDescription }
    }

    private func load(_ change: Change?) async {
        guard !busy else { return }
        let original = backend.baseURL
        busy = true
        defer { busy = false }
        status = ""
        do {
            if let change {
                guard group == change.group else { return }
                let suffix = group == "agents" ? "AGENT" : "SCHEDULE"
                let request = ["id":change.job.id,"expectedStatus":change.job.status,"expectedDue":change.job.due,
                               "due":change.time.ISO8601Format(),"confirm":change.action.uppercased()+" PUBLIC "+suffix]
                let receipt: Receipt = try await backend.post("/"+group+"/"+change.action,body:request)
                guard receipt.id == change.job.id || receipt.cancelled == true || receipt.removed == true else {
                    throw URLError(.badServerResponse)
                }
                status = "Server confirmed " + change.action + ". "
                jobs.removeAll { $0.id == change.job.id }
            }
            let queue: Queue = try await backend.post("/"+group+"/jobs")
            guard original == backend.baseURL else { return }
            jobs = queue.jobs
            status += queue.enabled ? "\(jobs.count) jobs" : "Scheduling disabled."
        } catch { status += error.localizedDescription }
    }
}
