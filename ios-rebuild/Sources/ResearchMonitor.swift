import SwiftUI

struct SourceCitation: View {
    let source: CompassSource
    var body: some View {
        VStack(alignment: .leading) {
            Text(verbatim: source.title)
            if source.url.scheme == "https", source.url.host != nil, source.url.user == nil, source.url.password == nil {
                Link(destination: source.url) { Text(verbatim: source.url.absoluteString).font(.caption) }
                NavigationLink("Review evidence") { EvidenceEditor(source: source) }
            } else { Text("Unsupported source URL").font(.caption) }
        }
    }
}

private struct MonitorJob: Decodable, Identifiable {
    struct Change: Decodable {
        let baseline: Bool
        let added, absent, changed: [String]
        let retained: Int
    }
    struct Run: Decodable {
        let at, answer: String
        let ok: Bool
        let sources: [CompassSource]
        let changes: Change?
    }
    let id, question, due, status, `repeat`: String
    let runs: [Run]
}
private struct MonitorResponse: Decodable { let enabled: Bool; let jobs: [MonitorJob] }
private struct MonitorReceipt: Decodable { let id: String?; let cancelled, removed: Bool? }

struct ResearchMonitor: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var topic = ""
    init(initialTopic:String = "") {
        _topic = State(initialValue:initialTopic)
    }
    @State private var cadence = "weekly"
    @State private var due = Date().addingTimeInterval(3600)
    @State private var jobs = [MonitorJob]()
    @State private var status = ""
    @State private var busy = false
    @State private var action: Action?
    @State private var filter = ""
    @AppStorage("saved.ResearchMonitor.mode") private var mode = "All"
    private var visibleJobs: [MonitorJob] {
        jobs.filter { job in
            let matches = filter.isEmpty || job.question.localizedCaseInsensitiveContains(filter) ||
                job.runs.contains { $0.answer.localizedCaseInsensitiveContains(filter) ||
                    $0.sources.contains { $0.title.localizedCaseInsensitiveContains(filter) } }
            if mode == "Failed" { return matches && (job.status == "failed" || job.runs.last?.ok == false) }
            if mode == "Changed" {
                guard let delta = job.runs.last?.changes, !delta.baseline else { return false }
                return matches && (!delta.added.isEmpty || !delta.changed.isEmpty || !delta.absent.isEmpty)
            }
            return matches
        }
    }
    private struct Action: Identifiable {
        let id = UUID()
        let route, label, target: String
        var frequency: String?
        var firstRun: Date?
    }

    var body: some View {
        CompassForm {
            NavigationLink("Evidence notebook and cited reports") { EvidenceDesk() }
            Section {
                TextField("Public topic", text: $topic).guideField("Public topic",empty:topic.isEmpty)
                Picker("Frequency", selection: $cadence) {
                    ForEach(["once", "daily", "weekly"], id: \.self) { Text($0.capitalized) }
                }
                DatePicker("Next run", selection: $due, in: Date.now...Date.now.addingTimeInterval(31 * 86400))
                Button("Review monitor") {
                    action = Action(route: "schedule", label: "Schedule \(cadence) search for “\(topic)” from \(due.formatted())?", target: topic, frequency: cadence, firstRun: due)
                }.disabled(!(3...120).contains(topic.utf16.count) || due <= .now)
            } footer: {
                Text("The backend saves this topic and searches Wikipedia while it runs. Use a news agent for current events. Use public information only. Daily and weekly repeat intervals are fixed hours.")
            }
            Section {
                Button("Refresh monitors") { Task { await perform(nil) } }
                if busy { ProgressView() }
                if !status.isEmpty { Text(status) }
            }
            if !jobs.isEmpty {
                Section("Monitor history") {
                    TextField("Topic, answer or title", text: $filter).guideField("Topic, answer or title",empty:filter.isEmpty)
                    Picker("Latest run", selection: $mode) {
                        ForEach(["All", "Failed", "Changed"], id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                }
            }
            ForEach(visibleJobs) { job in
                Section(job.question) {
                    Text(job.status.capitalized + " • " + job.repeat + " • " + job.due).font(.caption)
                    Button("Copy settings into schedule form") {
                        topic = job.question
                        cadence = job.repeat
                        due = Date().addingTimeInterval(3600)
                        status = "Copied settings. Review the new time above before scheduling."
                    }
                    ForEach(job.runs.reversed(), id: \.at) { run in
                        DisclosureGroup(run.at + (run.ok ? "" : " • failed")) {
                            Text(verbatim: run.answer).textSelection(.enabled)
                            if let change = run.changes {
                                Text(change.baseline ? "First successful result" : "\(change.added.count) new • \(change.changed.count) retitled • \(change.retained) retained • \(change.absent.count) absent")
                                    .font(.caption)
                                if !change.absent.isEmpty {
                                    DisclosureGroup("Missing from these results") {
                                        Text(verbatim: change.absent.joined(separator: "\n")).textSelection(.enabled)
                                    }
                                }
                            }
                            ForEach(run.sources) { item in
                                SourceCitation(source: item)
                                if run.changes?.changed.contains(item.id) == true { Text("Title changed").font(.caption) }
                                if run.changes?.added.contains(item.id) == true { Text("New in results").font(.caption) }
                            }
                            if run.ok {
                                let citations = run.sources.map { $0.title + "\n" + $0.id }.joined(separator: "\n")
                                ResearchFiling(content: [job.question, run.at, run.answer, citations].joined(separator: "\n\n"))
                            }
                        }
                    }
                    let active = ["queued", "running"].contains(job.status)
                    Button(active ? "Cancel monitor" : "Remove server history", role: .destructive) {
                        action = Action(route: active ? "cancel" : "remove", label: (active ? "Cancel " : "Delete server history for ") + job.question + "?", target: job.id)
                    }
                }
            }
        }
        .disabled(busy)
        .pageIdentity("ResearchMonitor").navigationTitle("Source monitors")
        .onChange(of: api.baseURL) { _, _ in jobs = []; status = ""; action = nil }
        .confirmationDialog(action?.label ?? "", isPresented: Binding(get: { action != nil }, set: { if !$0 { action = nil } }), titleVisibility: .visible, presenting: action) { choice in
            Button("Confirm " + choice.route) { Task { await perform(choice) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func perform(_ action: Action?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        status = ""
        do {
            if let action {
                let body: [String: Any]
                if action.route == "schedule" {
                    guard let frequency = action.frequency, let first = action.firstRun, first > Date() else {
                        status = "Select a future time and review again."
                        return
                    }
                    body = ["question": action.target, "repeat": frequency, "due": first.ISO8601Format(), "confirm": "SCHEDULE PUBLIC TOPIC"]
                } else {
                    body = ["id": action.target, "confirm": action.route.uppercased() + " PUBLIC SCHEDULE"]
                }
                let receipt: MonitorReceipt = try await api.post("/research/" + action.route, body: body)
                guard receipt.id != nil || receipt.cancelled == true || receipt.removed == true else { throw URLError(.badServerResponse) }
                status = "Server confirmed \(action.route). "
                if action.route == "schedule" { topic = "" }
            }
            let response: MonitorResponse = try await api.post("/research/jobs")
            jobs = response.jobs
            status += response.enabled ? "\(jobs.count) monitors" : "Background research is disabled."
        } catch { status += error.localizedDescription }
    }
}
