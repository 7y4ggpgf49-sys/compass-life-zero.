import SwiftUI
import SwiftData
import MessageUI

private struct Report: Decodable {
    struct Period: Decodable { let name, detail: String }
    let provider: String?
    let answer: String?
    let articles, sources: [CompassSource]?
    let periods: [Period]?
}

struct ResearchDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var topic = ""
    @State private var kind = "Search"
    @State private var lat = ""
    @State private var lon = ""
    @Environment(\.modelContext) private var context
    @State private var report: Report?
    @State private var heading = ""
    @State private var saved = false
    @State private var fallback = false
    @State private var status = ""
    @State private var busy = false
    private let paths = ["Analysis":"/agents/think","Search":"/research","Papers":"/research/scholarly","News":"/live/news","Weather":"/live/weather","Free AI":"/chat/backup"]
    var body: some View {
        Form {
            Section("External lookup • public information only") {
                Picker("Source",selection: $kind) {
                    ForEach(paths.keys.sorted(),id: \.self) { Text($0) }
                }
                if kind == "Weather" {
                    TextField("US latitude",text: $lat)
                    TextField("US longitude",text: $lon)
                } else { TextField("Topic or question",text: $topic,axis: .vertical) }
                if kind == "Analysis" {
                    Text("AI interpretation only. Your server can use Ollama, Groq or OpenRouter. Check claims against original sources.")
                    Toggle("Allow another configured free provider on failure", isOn: $fallback)
                }
                Button(kind == "Free AI" ? "Send this question to OpenRouter" : "Run lookup") { Task { await run() } }
            }.disabled(busy)
            if busy { ProgressView() }
            if !status.isEmpty { Text(status) }
            if let report {
                Text(heading).font(.headline)
                if let provider = report.provider { Text("AI analysis from " + provider) }
                Button(saved ? "Saved to Studio drafts" : "Save report and sources to Studio") {
                    saveReport(report)
                }.disabled(saved)
                if let answer = report.answer { Text(answer).textSelection(.enabled) }
                ForEach(report.periods ?? [],id: \.name) { period in
                    VStack(alignment: .leading) { Text(period.name).bold(); Text(period.detail) }
                }
                ForEach(report.articles ?? report.sources ?? []) { item in
                    VStack(alignment: .leading) { Text(item.title); Text(item.url.absoluteString).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                }
            }
        }.navigationTitle("Research")
    }
    private func saveReport(_ result: Report) {
        var lines = [heading]
        if let provider = result.provider { lines.append("AI interpretation by " + provider) }
        if let answer = result.answer { lines.append(answer) }
        for period in result.periods ?? [] { lines.append(period.name + " — " + period.detail) }
        for item in result.articles ?? result.sources ?? [] {
            lines.append(item.title + "\n" + item.url.absoluteString)
        }
        let db = ModelContext(context.container)
        db.insert(DailyRecord("Draft", lines.joined(separator: "\n\n"), 0))
        do { try db.save(); saved = true } catch { status = error.localizedDescription }
    }

    private func run() async {
        guard !busy, let path = paths[kind] else { return }
        busy = true
        defer { busy = false }
        status = ""
        report = nil
        saved = false
        heading = kind + " · " + (kind == "Weather" ? "" : topic + " · ") + Date.now.formatted()
        var body: [String:Any] = ["question":topic]
        if kind == "Weather" {
            guard let a = Double(lat), let b = Double(lon) else { status = "Enter coordinates in decimal degrees."; return }
            body = ["lat":a,"lon":b]
        }
        if kind == "Analysis" { body = ["topic": topic, "confirm": "ANALYZE PUBLIC TOPIC", "allowFallback": fallback] }
        if kind == "Free AI" { body["confirm"] = "SEND QUESTION TO FREE BACKUP" }
        do {
            let response: Report = try await api.post(path,body: body)
            report = response
            if response.articles?.isEmpty == true { status = "No matching headlines." }
        } catch { status = error.localizedDescription }
    }
}

private struct Mission: Identifiable, Decodable {
    struct Run: Decodable { let answer, at: String }
    let id, input, status, due: String
    let runs: [Run]
}
private struct QueueResponse: Decodable { let jobs: [Mission]; let enabled: Bool }
private struct CancelResult: Decodable { let cancelled: Bool }

struct AgentDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var jobs: [Mission] = []
    @State private var topic = ""
    @State private var kind = "search"
    @State private var interval = "once"
    @State private var due = Date().addingTimeInterval(3600)
    @State private var status = ""
    @State private var busy = false
    @State private var confirm = false
    @State private var request = UUID()
    var body: some View {
        Form {
            Section("Public research") {
                TextField("Public topic",text: $topic)
                Picker("Source",selection: $kind) { Text("Search").tag("search"); Text("News").tag("news") }
                Picker("Frequency",selection: $interval) {
                    ForEach(["once","daily","weekly"],id: \.self) { Text($0.capitalized) }
                }
                DatePicker("First run",selection: $due,in: Date.now...)
                Button("Review schedule") { confirm = true }.disabled(topic.count < 3)
                Text("The server stores this topic. Jobs run while the server is awake.").font(.caption)
            }
            Section {
                Button("Refresh jobs") { Task { await load() } }
                Text(status)
                if busy { ProgressView() }
            }
            ForEach(jobs) { job in
                Section(job.input) {
                    Text(job.status.capitalized + " · " + job.due).font(.caption)
                    ForEach(job.runs.reversed(),id: \.at) { run in
                        Text(run.at).font(.caption)
                        Text(run.answer).textSelection(.enabled)
                    }
                    if ["queued","running"].contains(job.status) {
                        Button("Cancel job",role: .destructive) { Task { await load("cancel",job.id) } }
                    } else if job.status == "failed" {
                        Button("Retry job") { Task { await load("retry",job.id) } }
                    }
                }
            }
        }.disabled(busy).navigationTitle("Agents")
        .onChange(of: topic) { _,_ in request = UUID() }
        .onChange(of: due) { _,_ in request = UUID() }
        .onChange(of: kind) { _,_ in request = UUID() }
        .onChange(of: interval) { _,_ in request = UUID() }
        .confirmationDialog("Schedule \(kind) for \(topic) \(interval) starting \(due.formatted())?",isPresented: $confirm,titleVisibility: .visible) {
            Button("Schedule public research") { Task { await load("schedule") } }
        }
    }
    private func load(_ action: String = "", _ id: String = "") async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        status = ""
        do {
            if action == "schedule" {
                let _: Mission = try await api.post("/agents/schedule",body: ["confirm":"SCHEDULE PUBLIC AGENT","kind":kind,"input":topic,"repeat":interval,"due":due.ISO8601Format(),"requestId":request.uuidString])
                status = "Scheduled. "
                topic = ""
            } else if action == "cancel" {
                let _: CancelResult = try await api.post("/agents/cancel",body:["id":id,"confirm":"CANCEL PUBLIC AGENT"])
            } else if action == "retry" {
                let _: Mission = try await api.post("/agents/retry",body:["id":id,"confirm":"RETRY PUBLIC AGENT"])
            }
            let queue: QueueResponse = try await api.post("/agents/jobs")
            jobs = queue.jobs
            status += queue.enabled ? "\(jobs.count) jobs" : "Agent service disabled."
        } catch { status += error.localizedDescription }
    }
}

private struct Letter: Decodable, Identifiable {
    let id, subject, from, snippet: String
    let body: String?
}
private struct Inbox: Decodable { let messages: [Letter] }
struct MailDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var messages: [Letter] = []
    @State private var status = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var composing = false
    var body: some View {
        Form {
            Section("New message") {
                TextField("Subject",text: $subject)
                TextField("Message",text: $bodyText,axis: .vertical).lineLimit(3...12)
                Button("Review in Apple Mail") {
                    if MFMailComposeViewController.canSendMail() { composing = true }
                    else { status = "Set up Apple Mail to send messages." }
                }
            }
            Section("Linked Gmail account") {
                Button("Load latest five messages") { Task {
                    do {
                        let inbox: Inbox = try await api.post("/gmail/inbox")
                        messages = inbox.messages
                        status = messages.isEmpty ? "Inbox empty." : ""
                    } catch { status = error.localizedDescription }
                } }
                Text(status)
                ForEach(messages) { letter in
                    DisclosureGroup(letter.subject) {
                        Text(letter.from)
                        Text(letter.body ?? letter.snippet).textSelection(.enabled)
                        Button("Read email") { Task {
                            do {
                                let full: Letter = try await api.post("/gmail/read",body:["id":letter.id])
                                if let i = messages.firstIndex(where: { $0.id == full.id }) { messages[i] = full }
                            } catch { status = error.localizedDescription }
                        } }
                    }
                }
            }
        }.navigationTitle("Mail").sheet(isPresented: $composing) { MailSheet(subject: subject, text: bodyText) }
    }
}
private struct MailSheet: UIViewControllerRepresentable {
    let subject, text: String
    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        func mailComposeController(_ controller: MFMailComposeViewController,didFinishWith result: MFMailComposeResult,error: Error?) { controller.dismiss(animated: true) }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let sheet = MFMailComposeViewController()
        sheet.mailComposeDelegate = context.coordinator
        sheet.setSubject(subject)
        sheet.setMessageBody(text,isHTML: false)
        return sheet
    }
    func updateUIViewController(_ controller: MFMailComposeViewController,context: Context) {}
}

