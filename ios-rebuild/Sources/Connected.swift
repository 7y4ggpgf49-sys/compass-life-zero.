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
    @AppStorage("saved.Connected.kind") private var kind = "Search"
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
        CompassForm {
            NavigationLink("Document library and research folders") { DocumentIndex() }
            NavigationLink("Monitor public sources") { ResearchMonitor() }
            Section("External lookup • public information only") {
                Picker("Source",selection: $kind) {
                    ForEach(paths.keys.sorted(),id: \.self) { Text($0) }
                }
                if kind == "Weather" {
                    TextField("US latitude",text: $lat).guideField("US latitude",empty:lat.isEmpty)
                    TextField("US longitude",text: $lon).guideField("US longitude",empty:lon.isEmpty)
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
                if let provider = report.provider { Text("Provider • " + provider) }
                ResearchFiling(content: reportText(report))
                ShareLink("Export latest report and citations",item:reportText(report))
                Button(saved ? "Saved to Studio drafts" : "Save report and sources to Studio") {
                    saveReport(report)
                }.disabled(saved)
                if let answer = report.answer { Text(answer).textSelection(.enabled) }
                ForEach(report.periods ?? [],id: \.name) { period in
                    VStack(alignment: .leading) { Text(period.name).bold(); Text(period.detail) }
                }
                ForEach(report.articles ?? report.sources ?? []) { item in
                    SourceCitation(source: item)
                }
            }
        }.pageIdentity("ResearchDesk").navigationTitle("Research")
        .modifier(RememberEntry(key:"research",active:true,value:Binding(get:{
            SavedEntry(name:topic,details:"")
        },set:{ topic = $0.name })))
        .scrollDismissesKeyboard(.interactively)
    }
    private func reportText(_ result: Report) -> String {
        var lines = [heading]
        if let provider = result.provider { lines.append("Provider • " + provider) }
        if let answer = result.answer { lines.append(answer) }
        for period in result.periods ?? [] { lines.append(period.name + " — " + period.detail) }
        for item in result.articles ?? result.sources ?? [] {
            lines.append(item.title + "\n" + item.url.absoluteString)
        }
        return lines.joined(separator: "\n\n")
    }

    private func saveReport(_ result: Report) {
        let db = ModelContext(context.container)
        db.insert(DailyRecord("Draft", reportText(result), 0))
        do { try db.save(); saved = true } catch { status = error.localizedDescription }
    }

    private func run() async {
        guard !busy, let path = paths[kind] else { return }
        busy = true
        defer { busy = false }
        status = ""
        report = nil
        saved = false
        let role = ["Analysis", "Free AI"].contains(kind) ? "AI interpretation • " : ""
        heading = role + kind + " · " + (kind == "Weather" ? "" : topic + " · ") + Date.now.formatted()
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
    struct Run: Decodable {
        let answer, at: String
        let ok: Bool?
        let sources: [CompassSource]?
    }
    let id, input, status, due: String
    let kind: String?
    let runs: [Run]
}
private struct QueueResponse: Decodable { let jobs: [Mission]; let enabled: Bool }
private struct CancelResult: Decodable { let cancelled: Bool }

struct ServerResearchDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @AppStorage("agents.outcome") private var outcome = 0
    @State private var jobs: [Mission] = []
    private var queue:[Mission] {
        jobs.filter { job in
            switch outcome {
            case 1: return job.runs.isEmpty
            case 2: return job.runs.last?.ok == false
            default: return true
            }
        }
    }
    @State private var topic = ""
    @State private var kind = "search"
    @State private var interval = "once"
    @State private var due = Date().addingTimeInterval(3600)
    @State private var status = ""
    @State private var busy = false
    @State private var confirm = false
    @State private var request = UUID()
    var body: some View {
        CompassForm {
            NavigationLink("Manage agents and research schedules") { AutomationControls() }
            Section("Public research") {
                Picker("Source",selection: $kind) {
                    Text("Search").tag("search")
                    Text("News").tag("news")
                    Text("Public page").tag("browser")
                    Text("Explore related pages").tag("explore")
                }
                if kind == "browser" || kind == "explore" {
                    if kind == "explore" {
                        Text("Each run reads the seed page and up to two linked pages on the same site. It saves excerpts and citations. Each page counts toward the daily limit.").font(.caption)
                    }
                    TextField("Public HTTPS address", text: $topic)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Only approved English Wikipedia, MDN or Python documentation pages. No login or query strings. Server browser support required. Page scripts are disabled.").font(.caption)
                } else { TextField("Public topic",text: $topic).guideField("Public topic",empty:topic.isEmpty) }
                Picker("Frequency",selection: $interval) {
                    ForEach(["once","daily","weekly"],id: \.self) { Text($0.capitalized) }
                }
                DatePicker("First run",selection: $due,in: Date.now...Date.now.addingTimeInterval(31*86400))
                Button("Review schedule") { confirm = true }.disabled(topic.count < 3)
                Text("The server stores this topic. Jobs run while the server is awake.").font(.caption)
            }
            Section {
                Button("Refresh jobs") { Task { await load() } }
                Text(status)
                if busy { ProgressView() }
            }
            if !jobs.isEmpty {
                Picker("Run history",selection:$outcome) {
                    Text("All").tag(0)
                    Text("Not run").tag(1)
                    Text("Failed").tag(2)
                }.pickerStyle(.segmented)
                if queue.isEmpty { Text("No agents match this outcome.") }
            }
            ForEach(queue) { job in
                Section(job.input) {
                    if job.kind == "explore" { Text("Includes up to two same-site links").font(.caption) }
                    Text(job.status.capitalized + " · " + job.due).font(.caption)
                    ForEach(job.runs.reversed(),id: \.at) { run in
                        Text(run.at).font(.caption)
                        Text(verbatim: run.answer).textSelection(.enabled)
                        ForEach(run.sources ?? []) { source in SourceCitation(source: source) }
                        if run.ok == true {
                            let citations = (run.sources ?? []).map { $0.title + "\n" + $0.id }.joined(separator: "\n")
                            ResearchFiling(content: [job.input, run.at, run.answer, citations].joined(separator: "\n\n"))
                        }
                    }
                    Text("Use Manage agents and research schedules to update this job.").font(.caption)
                }
            }
        }.disabled(busy).pageIdentity("AgentDesk").navigationTitle("Research jobs")
        .onChange(of: api.baseURL) { _,_ in jobs = []; status = ""; confirm = false; request = UUID() }
        .onChange(of: topic) { _,_ in request = UUID() }
        .onChange(of: due) { _,_ in request = UUID() }
        .onChange(of: kind) { _,_ in request = UUID() }
        .onChange(of: interval) { _,_ in request = UUID() }
        .confirmationDialog("Schedule \(kind) for \(topic) \(interval) starting \(due.formatted())?",isPresented: $confirm,titleVisibility: .visible) {
            Button(kind == "explore" ? "Approve page and up to two same-site links per run" : "Schedule public research") { Task { await load("schedule") } }
        }
    }
    private func load(_ action: String = "") async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        status = ""
        do {
            if action == "schedule" {
                var payload: [String:Any] = ["confirm":"SCHEDULE PUBLIC AGENT","kind":kind,"input":topic,"repeat":interval,"due":due.ISO8601Format(),"requestId":request.uuidString]
                if kind == "explore" { payload["scope"] = "FOLLOW TWO SAME SITE LINKS" }
                let _: Mission = try await api.post("/agents/schedule",body:payload)
                status = "Scheduled. "
                topic = ""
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
    let date: String?

    // Extract matching sentences without sending private email to a model.
    var highlights: String {
        let text = body ?? snippet
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .bySentences) { value, _, _, _ in
            if let value { sentences.append(value.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let important = sentences.filter { line in
            ["please", "deadline", "due ", "confirm", "appointment", "meeting", "?"].contains {
                line.localizedCaseInsensitiveContains($0)
            }
        }
        let chosen = important.isEmpty ? sentences : important
        return String(chosen.prefix(3).joined(separator: "\n").prefix(700))
    }
}
private struct Inbox: Decodable { let messages: [Letter] }
struct MailDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var messages: [Letter] = []
    @State private var status = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var composing = false
    @State private var mailQuery = ""
    @State private var flagged: Set<String> = []
    @State private var flaggedOnly = false
    private var filtered: [Letter] {
        messages.filter { item in
            (!flaggedOnly || flagged.contains(item.id)) &&
            (mailQuery.isEmpty || [item.from, item.subject, item.body ?? item.snippet].contains { $0.localizedCaseInsensitiveContains(mailQuery) })
        }
    }
    var body: some View {
        CompassForm("MailDesk",["New message", "Linked Gmail account"]) {
            NavigationLink("Linked Gmail and Google Calendar") { GoogleDesk() }
            NavigationLink("Contacts, calls, SMS and templates") { MessageDesk() }
            Section("New message") {
                TextField("Subject",text: $subject).guideField("Subject",empty:subject.isEmpty)
                TextEditor(text:$bodyText).frame(minHeight:150)
                    .accessibilityLabel("Message").guideField("Message",empty:bodyText.isEmpty)
                Text("\(bodyText.split(whereSeparator: { $0.isWhitespace }).count) words")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Text("This draft stays on this device until cleared. Sending in Apple Mail does not clear the local copy.").font(.caption)
                if !subject.isEmpty || !bodyText.isEmpty {
                    Button("Clear local draft",role:.destructive) { subject = ""; bodyText = "" }
                }
                Button("Review in Apple Mail") {
                    if MFMailComposeViewController.canSendMail() { composing = true }
                    else { status = "Set up Apple Mail to send messages." }
                }
            }.id("New message")
            Section("Linked Gmail account") {
                Button("Load latest five messages") { Task {
                    do {
                        let inbox: Inbox = try await api.post("/gmail/inbox")
                        messages = inbox.messages
                        status = messages.isEmpty ? "Inbox empty." : ""
                    } catch { status = error.localizedDescription }
                } }
                Text(status)
                if !messages.isEmpty {
                    TextField("Filter loaded email", text: $mailQuery)
                    Toggle("Only flagged in this session", isOn: $flaggedOnly)
                }
                ForEach(filtered) { letter in
                    DisclosureGroup(letter.subject) {
                        Text(verbatim: letter.from)
                        if let date = letter.date { Text(verbatim: date).font(.caption) }
                        Button(flagged.contains(letter.id) ? "Unflag locally" : "Flag for this session") {
                            if flagged.contains(letter.id) { flagged.remove(letter.id) } else { flagged.insert(letter.id) }
                        }
                        if letter.body != nil {
                            DisclosureGroup("On-device highlights • excerpts") {
                                Text(verbatim: letter.highlights).textSelection(.enabled)
                            }
                        }
                        Text(verbatim: letter.body ?? letter.snippet).textSelection(.enabled)
                        NavigationLink("Follow up or review dates") {
                            MailFollowUp(subject: letter.subject, contents: letter.subject + "\n" + (letter.body ?? letter.snippet))
                        }
                        Button("Read email") { Task {
                            do {
                                let full: Letter = try await api.post("/gmail/read",body:["id":letter.id])
                                if let i = messages.firstIndex(where: { $0.id == full.id }) { messages[i] = full }
                            } catch { status = error.localizedDescription }
                        } }
                    }
                }
            }.id("Linked Gmail account")
        }.pageIdentity("MailDesk").navigationTitle("Mail")
        .modifier(RememberEntry(key:"mail-composer",active:true,value:Binding(get:{
            SavedEntry(name:subject,details:bodyText)
        },set:{ subject = $0.name; bodyText = $0.details })))
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: api.baseURL) { _, _ in messages = []; flagged = []; mailQuery = ""; status = "" }
        .sheet(isPresented: $composing) { MailSheet(subject: subject, text: bodyText) }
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

