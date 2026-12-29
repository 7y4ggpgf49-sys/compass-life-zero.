import SwiftUI
import SwiftData
import NaturalLanguage

/// An allowance is device-only and tied to a specific revision, so editing a note
/// invalidates the previous selection. Each send also needs a one-turn opt-in.
struct MemoryAllowance: Codable {
    let id: UUID
    let revision: Date
    let until: Date

    static func list(_ data: Data) -> [Self] {
        ((try? JSONDecoder().decode([Self].self,from:data)) ?? []).filter { $0.until > Date() }
    }
    func allows(_ note: CompassMemory) -> Bool {
        id == note.id && revision == note.updatedAt && until > Date() && MemoryPolicy.permitted(note.id)
    }
    static func selected(_ data: Data, notes: [CompassMemory]) -> [CompassMemory] {
        let active = list(data)
        return notes.filter { note in active.contains { $0.allows(note) } }
    }
}

struct MemoryAccess: View {
    @Query(sort: \CompassMemory.updatedAt,order:.reverse) private var notes: [CompassMemory]
    @AppStorage("friday.grants.v1") private var data = Data()
    @AppStorage("compass.memory.organization.v1") private var policyData = Data()
    @State private var days = 1
    @State private var search = ""
    var body: some View {
        let active = MemoryAllowance.selected(data,notes:notes)
        let policies = MemoryPolicy.read(policyData)
        CompassList {
            VStack(alignment:.leading) {
                ProgressView(value:Double(active.count),total:5) { Text("\(active.count) of 5 memory permissions") }
                ForEach(active) { note in Label(note.title,systemImage:"lock.open") }
            }.padding().compassCard().privacySensitive()
            Section {
                Text("Choose up to five memories for Friday on this device. Sharing also requires the next-request switch in Assistant settings. Editing a note ends its permission. Expiry leaves the note in Memory.")
                Picker("New permissions last",selection:$days) {
                    Text("1 day").tag(1)
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                Button("Remove all permissions",role:.destructive) { data = Data() }
            }
            Section("Selected · \(active.count) of 5") {
                ForEach(notes.filter { search.isEmpty || ($0.title + " " + $0.content).localizedCaseInsensitiveContains(search) }) { note in
                    let permission = MemoryAllowance.list(data).first { $0.allows(note) }
                    let blocked = policies[note.id.uuidString]?.permitsGrant == false
                    Button {
                        var grants = MemoryAllowance.list(data).filter { grant in
                            grant.id != note.id && active.contains(where: { $0.id == grant.id })
                        }
                        if permission == nil && grants.count < 5 {
                            grants.append(MemoryAllowance(id:note.id,revision:note.updatedAt,until:Date().addingTimeInterval(Double(days) * 86400)))
                        }
                        if let result = try? JSONEncoder().encode(grants) { data = result }
                    } label: {
                        HStack {
                            Image(systemName:permission == nil ? "circle" : "checkmark.circle.fill")
                            VStack(alignment:.leading) {
                                Text(note.title)
                                Text(note.content).font(.caption).foregroundStyle(.secondary)
                                if blocked { Text("Blocked in Memory organizer").font(.caption) }
                                if let permission { Text("Until " + permission.until.formatted()).font(.caption2) }
                            }
                        }
                    }.disabled(blocked || (permission == nil && active.count >= 5))
                }
            }
        }.pageIdentity("MemoryAccess").navigationTitle("AI memory access").searchable(text:$search)
    }
}

struct LocalSemanticSearch: View {
    @Query(sort: \CompassMemory.updatedAt,order:.reverse) private var notes: [CompassMemory]
    @State private var query = ""
    @State private var results: [UUID] = []
    @State private var state = ""
    @State private var job: Task<Void,Never>?
    @State private var edit: CompassMemory?
    var body: some View {
        CompassList {
            TextField("Search by idea or phrase",text:$query).onSubmit { search() }
            Button("Find related memories on device") { search() }.disabled(query.isEmpty || job != nil)
            if job != nil {
                ProgressView("Matching notes")
                Button("Stop search") { job?.cancel(); job = nil; state = "Search cancelled." }
            } else if notes.isEmpty {
                ContentUnavailableView("No saved notes",systemImage:"brain",description:Text("Add a memory before searching by meaning."))
            } else if !state.isEmpty && results.isEmpty {
                Button("Clear search") { query = ""; state = "" }
            }
            Text(state).font(.footnote)
            ForEach(results,id:\.self) { id in
                if let note = notes.first(where:{ $0.id == id }) {
                    Button { edit = note } label: {
                        VStack(alignment:.leading) {
                            Text(note.title)
                            Text(note.content).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.pageIdentity("LocalSemanticSearch").navigationTitle("Related memories")
        .orbitSheet(item:$edit) { AddNativeMemorySheet(original:$0) }
        .onDisappear { job?.cancel(); job = nil }
    }

    private func search() {
        let input = String(query.prefix(200)).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !input.isEmpty, job == nil else { return }
        let candidates = notes.prefix(400).map { ($0.id,String(($0.title + " " + $0.content).prefix(350))) }
        state = "Searching recent memories…"
        results = []
        job = Task {
            let answer = await Self.rank(input,candidates)
            guard !Task.isCancelled else { return }
            results = answer.0
            state = (answer.1 ? "English semantic and phrase matches" : "Phrase matches • English embedding unavailable") + " · \(results.count) of \(candidates.count) recent notes"
            job = nil
        }
    }

    nonisolated static func rank(_ query:String,_ candidates:[(UUID,String)]) async -> ([UUID],Bool) {
        let model = NLEmbedding.sentenceEmbedding(for:.english)
        let words = Set(query.lowercased().split { !$0.isLetter && !$0.isNumber })
        var hits: [(UUID,Double)] = []
        for (id,text) in candidates {
            if Task.isCancelled { break }
            let tokens = Set(text.lowercased().split { !$0.isLetter && !$0.isNumber })
            let overlap = Double(tokens.intersection(words).count) / Double(max(1,words.count))
            let distance = model?.distance(between:query,and:text) ?? 2
            let score = max(0,1 - distance) + overlap + (text.localizedCaseInsensitiveContains(query) ? 2 : 0)
            if score >= 0.3 { hits.append((id,score)) }
        }
        return (hits.sorted { $0.1 > $1.1 }.prefix(20).map { $0.0 },model != nil)
    }
}
