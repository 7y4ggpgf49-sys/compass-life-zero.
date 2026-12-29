import SwiftUI
import SwiftData

private struct LifeHit: Identifiable {
    let source:CompassSource
    let excerpt:String
    var id:String { source.id }
    var amount:Double? { LifeWorkflows.dollars(source.title + " " + excerpt) }
    var quote:String { amount.map { $0.formatted(.currency(code:"USD")) } ?? "No dollar amount" }
}

private struct LifeResearchReply: Decodable {
    let answer:String
    let provider:String?
    let sources:[CompassSource]?
    var results:[LifeHit] {
        let lines = answer.components(separatedBy:"\n")
        return (sources ?? []).compactMap { source in
            guard source.url.scheme == "https", source.url.host != nil, source.url.user == nil, source.url.password == nil else { return nil }
            var excerpt = ""
            if let i = lines.firstIndex(where:{ $0.hasSuffix(source.title) }), lines.indices.contains(i+1) {
                excerpt = String(lines[i+1].prefix(500))
            }
            return LifeHit(source:source,excerpt:excerpt)
        }
    }
}

struct LifeDiscovery: View {
    @Binding var entry:LifeEntry
    @EnvironmentObject private var api:CompassBackend
    @Environment(\.modelContext) private var context
    @State private var topic = ""
    @State private var location = ""
    @State private var budget = ""
    @State private var working = false
    @State private var hits = [LifeHit]()
    @State private var status = ""
    @State private var report = ""
    @State private var selected = Set<String>()
    @State private var confirm = false
    @State private var searchTopic = ""
    @State private var request = UUID()
    @State private var schedule = false
    @AppStorage("life.public.watches.1") private var savedWatches = Data()
    private struct Scheduled:Decodable { let id:String }
    private var searches:[String] {
        let subject = [topic,location].joined(separator:" ").trimmingCharacters(in:.whitespacesAndNewlines)
        let suffix:[String]
        switch entry.kind {
        case .job: suffix = ["open positions apply careers","job openings salary qualifications"]
        case .training: suffix = ["certification official eligibility exam cost","certification preparation syllabus renewal"]
        case .price: suffix = ["buy price shipping","review specifications warranty alternatives"]
        case .rent: suffix = ["apartments for rent listings","available rental lease monthly deposit"]
        case .trip,.ride,.stay,.stop: suffix = ["travel advisories closures traffic","weather delays transportation disruptions"]
        case .service,.oil: suffix = ["manufacturer service bulletin recall","diagnostic symptoms repair guidance"]
        default: suffix = ["primary sources evidence","contrary evidence limitations"]
        }
        return suffix.map { subject + " " + $0 }
    }
    private var sorted:[LifeHit] {
        let terms = LifeWorkflows.parts(searchTopic.replacingOccurrences(of:" ",with:",")).map { $0.lowercased() }
        func score(_ item:LifeHit) -> Int {
            let words = (item.source.title + " " + item.excerpt).lowercased()
            return terms.filter { words.contains($0) }.count
        }
        return hits.sorted {
            if [.price,.rent].contains(entry.kind),$0.amount != $1.amount { return ($0.amount ?? .infinity) < ($1.amount ?? .infinity) }
            return score($0) > score($1)
        }
    }
    var body: some View {
        CompassForm("LifeDiscovery",["Discover public sources", "Automatic monitoring"]) {
            if !hits.isEmpty {
                let publishers = Set(hits.compactMap { $0.source.url.host })
                HStack {
                    Label("\(publishers.count) domains",systemImage:"globe")
                    Spacer()
                    Text("\(selected.count) selected").monospacedDigit()
                }.padding().compassCard().fridayLens()
            }
            Section("Discover public sources") {
                TextField("Public topic or role",text:$topic,axis:.vertical)
                TextField("Area or extra keywords",text:$location)
                if [.price,.rent].contains(entry.kind) { TextField("Budget in USD",text:$budget).guideField("Budget in USD",empty:budget.isEmpty).keyboardType(.decimalPad) }
                ForEach(searches,id:\.self) { Text(verbatim:$0).font(.caption) }
                Text("Sends both displayed queries to your configured research service. Remove personal details. Search excerpts can be stale, inaccurate or unrelated.").font(.caption)
                Button("Run both searches") { Task { await discover() } }.disabled(topic.count < 2 || topic.count+location.count > 180 || !api.isConfigured)
                if working { ProgressView() }
                if !status.isEmpty { Text(verbatim:status) }
            }.id("Discover public sources")
            Section("Automatic monitoring") {
                Text("Save the first displayed query on this iPhone and send it to the configured server when Life projects opens, at most once a day. Up to five public queries. Your configured search provider may charge for requests.").font(.caption)
                Button("Enable daily search on open") {
                    var list = LifeWatch.read(savedWatches)
                    guard list.count < 5, !list.contains(where:{ $0.query == searches[0] && $0.backend == api.baseURL }) else {
                        status = "Already saved or at capacity. Manage saved searches in Life projects."
                        return
                    }
                    list.append(LifeWatch(id:UUID(),backend:api.baseURL,query:searches[0]))
                    do {
                        savedWatches = try JSONEncoder().encode(list)
                        status = "Enabled. See Saved public searches in Life projects."
                    } catch { status = error.localizedDescription }
                }.disabled(topic.count < 2 || topic.count+location.count > 180 || !api.isConfigured)
                Text("Daily public news • \(searches[0])")
                Button("Review daily news monitor") { schedule = true }.disabled(topic.count < 2 || !(3...120).contains(searches[0].utf16.count))
                Text("Requires the news agent on a running server. Check Agents for changes. Travel news cannot guarantee route safety or replace emergency alerts.").font(.caption)
                NavigationLink("Monitor public references") { ResearchMonitor(initialTopic:String(searches[0].prefix(120))) }
                NavigationLink("Agent results and schedules") { AgentDesk() }
            }.id("Automatic monitoring")
            if !hits.isEmpty {
                Section("Ranked leads • \(hits.count)") {
                    if [.price,.rent].contains(entry.kind) {
                        Text("Sorted by the first dollar amount mentioned. Verify currency, units and fees. Missing amounts sort last.").font(.caption)
                    }
                    ForEach(sorted) { hit in
                        VStack(alignment:.leading,spacing:8) {
                            SourceCitation(source:hit.source)
                            if !hit.excerpt.isEmpty { Text(verbatim:hit.excerpt) }
                            if [.price,.rent].contains(entry.kind) {
                                Text(hit.quote).bold().monospacedDigit()
                                if let limit = Double(budget), let amount = hit.amount {
                                    Text(amount <= limit ? "Within entered budget" : "Over entered budget").font(.caption)
                                }
                            }
                            Button(selected.contains(hit.id) ? "Deselect" : "Select lead") {
                                if !selected.insert(hit.id).inserted { selected.remove(hit.id) }
                            }.buttonStyle(.bordered)
                        }
                    }
                    Button("Save \(selected.count) leads as separate records") { confirm = true }.disabled(selected.isEmpty)
                }
            }
            if !report.isEmpty {
                Section("Search record") {
                    Text(verbatim:report).textSelection(.enabled)
                    Button("Append to current notes") { entry.notes += "\n"+report; status = "Added to editor. Save the current record to keep it." }
                    ResearchFiling(content:report)
                }
            }
        }
        .pageIdentity("LifeDiscovery").navigationTitle("Discovery")
        .disabled(working)
        .onChange(of:searches) { _,_ in request = UUID(); hits = []; selected = []; report = ""; status = "" }
        .onChange(of:api.baseURL) { _,_ in hits = []; selected = []; report = ""; status = ""; request = UUID() }
        .confirmationDialog("Save selected leads locally as unverified records? No applications or bookings will be sent.",isPresented:$confirm,titleVisibility:.visible) {
            Button("Save selected leads") { save() }
        }
        .confirmationDialog("Store “\(searches[0])” on the server for daily news searches?",isPresented:$schedule,titleVisibility:.visible) {
            Button("Start daily monitoring") { Task { await monitor() } }
        }
    }
    private func discover() async {
        guard !working else { return }
        working = true
        defer { working = false }
        hits = []; selected = []; status = ""; report = ""; searchTopic = topic
        let endpoint = api.baseURL
        var reports = [String]()
        for query in searches {
            do {
                let reply:LifeResearchReply = try await api.post("/research",body:["question":query])
                guard endpoint == api.baseURL else { return }
                for hit in reply.results where !hits.contains(where:{ $0.id == hit.id }) { hits.append(hit) }
                reports.append([query,reply.provider ?? "Connected search",reply.answer].joined(separator:"\n"))
            } catch { reports.append(query+"\n"+error.localizedDescription) }
        }
        let links = hits.map { $0.source.title+"\n"+$0.id }.joined(separator:"\n")
        report = ([Date.now.formatted()]+reports+[links]).joined(separator:"\n\n")
        status = hits.isEmpty ? "No cited leads. Check the search record and provider settings." : "Review \(hits.count) distinct links. Confirm availability directly."
    }
    private func monitor() async {
        working = true
        defer { working = false }
        do {
            let _:Scheduled = try await api.post("/agents/schedule",body:["confirm":"SCHEDULE PUBLIC AGENT","kind":"news","input":searches[0],"repeat":"daily","due":Date.now.ISO8601Format(),"requestId":request.uuidString])
            status = "Daily monitor scheduled. Open Agent results and schedules to review or cancel."
        } catch { status = error.localizedDescription }
    }
    private func save() {
        let store = ModelContext(context.container)
        do {
            let kind:LifeKind = [.job,.training,.price,.rent].contains(entry.kind) ? entry.kind : .article
            let filter = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Life projects" })
            let prior = try store.fetch(filter).compactMap { LifeEntry.decode($0) }
            let group = entry.group.isEmpty ? String(searchTopic.prefix(100)) : entry.group
            var count = 0
            for hit in hits where selected.contains(hit.id) {
                guard !prior.contains(where:{ $0.kind == kind && $0.link == hit.id && $0.group == group }) else { continue }
                var lead = LifeEntry(kind,group:group)
                lead.title = String(hit.source.title.prefix(150))
                lead.link = hit.id
                lead.notes = "Unverified search excerpt • \(Date.now.formatted())\n"+hit.excerpt
                if kind == .job { lead["Posting"] = hit.excerpt }
                if kind == .training { lead["Provider"] = hit.source.url.host ?? "" }
                if kind == .price { lead["Seller"] = hit.source.url.host ?? "" }
                if kind == .article { lead["Claim"] = searchTopic }
                guard lead.validation == nil else { continue }
                let record = DailyRecord("Life projects",String(decoding:try JSONEncoder().encode(lead),as:UTF8.self),0)
                record.sourceID = "life1:"+lead.id.uuidString
                store.insert(record)
                count += 1
            }
            try store.save()
            selected = []
            status = "Saved \(count) new leads. Skipped duplicate or invalid records. Verify dollar amounts before entering them."
        } catch { status = error.localizedDescription }
    }
}

private struct LifeWatch: Codable, Identifiable {
    let id:UUID
    let backend:String
    let query:String
    var checked:Date?
    var titles = [String:String]()
    var changes = [String]()
    static func read(_ bytes:Data) -> [LifeWatch] {
        (try? JSONDecoder().decode([Self].self,from:bytes)) ?? []
    }
}

struct LifeWatchPanel: View {
    @EnvironmentObject private var api:CompassBackend
    @AppStorage("life.public.watches.1") private var data = Data()
    @State private var busy = false
    @State private var status = ""
    private var watches:[LifeWatch] { LifeWatch.read(data) }

    var body: some View {
        if !watches.isEmpty {
            Section("Saved public searches") {
                Text("Runs when you open Life projects, up to once a day for each saved query on its original server. Check listings and prices with the source.").font(.caption)
                ForEach(watches) { item in
                    DisclosureGroup(item.query) {
                        if item.backend != api.baseURL { Text("Paused until the original server is connected.") }
                        if let date = item.checked { Text("Checked " + date.formatted()).font(.caption) }
                        ForEach(item.changes.indices,id:\.self) { i in Text(verbatim:item.changes[i]) }
                        ForEach(item.titles.keys.sorted(),id:\.self) { key in
                            if let url = URL(string:key), url.scheme == "https" {
                                Link(item.titles[key] ?? key,destination:url)
                            }
                        }
                        Button("Remove saved search",role:.destructive) {
                            do { data = try JSONEncoder().encode(watches.filter { $0.id != item.id }) }
                            catch { status = error.localizedDescription }
                        }
                    }
                }
                if busy { ProgressView() }
                if !status.isEmpty { Text(verbatim:status) }
                Button("Refresh searches now") { Task { await run(force:true) } }.disabled(busy)
            }.task { await run(force:false) }
        }
    }

    private func run(force:Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        status = ""
        for item in watches where item.backend == api.baseURL {
            guard watches.contains(where:{ $0.id == item.id }) else { continue }
            guard !Task.isCancelled else { return }
            if !force, let prior = item.checked, Date.now.timeIntervalSince(prior) < 86400 { continue }
            do {
                let result:LifeResearchReply = try await api.post("/research",body:["question":item.query])
                guard api.baseURL == item.backend else { return }
                var latest = watches
                guard let index = latest.firstIndex(where:{ $0.id == item.id }) else { continue }
                var titles = [String:String]()
                var changes = [String]()
                for hit in result.results {
                    let label = hit.source.title + (hit.amount == nil ? "" : " • " + hit.quote)
                    titles[hit.id] = label
                    if let old = item.titles[hit.id] {
                        if old != label { changes.append("Changed • \(old) → \(label)") }
                    } else { changes.append("New • " + label) }
                }
                if titles.isEmpty { status = "No cited results for \(item.query). Retained the previous snapshot."; continue }
                for (key,label) in item.titles where titles[key] == nil { changes.append("Absent from this search • "+label) }
                latest[index].titles = titles
                latest[index].checked = Date()
                latest[index].changes = changes.isEmpty ? ["No title or dollar amount changes found."] : changes
                data = try JSONEncoder().encode(latest)
            } catch { status = error.localizedDescription }
        }
    }
}
