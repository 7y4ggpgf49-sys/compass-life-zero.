import SwiftUI
import SwiftData

struct MemoryPolicy: Codable {
    static let storage = "compass.memory.organization.v1"
    static let categories = ["General", "Preferences", "People", "Projects", "Goals", "Health", "Money", "Chat summaries"]
    var category = "General"
    var pinned = false
    var archived = false
    var restricted = false
    var review: Date?

    var overdue: Bool { review.map { $0 <= Date() } ?? false }
    var permitsGrant: Bool { !archived && !restricted && !overdue }

    static func read(_ data: Data) -> [String: Self] {
        (try? JSONDecoder().decode([String:Self].self, from: data)) ?? [:]
    }

    static func permitted(_ id: UUID) -> Bool {
        guard let data = UserDefaults.standard.data(forKey: storage), !data.isEmpty else { return true }
        guard let policies = try? JSONDecoder().decode([String:Self].self, from: data) else { return false }
        return policies[id.uuidString]?.permitsGrant ?? true
    }
}

struct MemoryLearning: View {
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var notes: [CompassMemory]
    @AppStorage("compass.memory.organization.v1") private var data = Data()
    @AppStorage("saved.MemoryLearning.filter") private var filter = "Active"
    @AppStorage("saved.MemoryLearning.category") private var category = "All topics"
    @State private var search = ""
    @State private var editor: CompassMemory?

    var body: some View {
        let policies = MemoryPolicy.read(data)
        let visible = notes.filter { note in
            let rule = policies[note.id.uuidString] ?? MemoryPolicy()
            if category != "All topics" && category != rule.category { return false }
            if !search.isEmpty && !(note.title + " " + note.content).localizedCaseInsensitiveContains(search) { return false }
            switch filter {
            case "Archive": return rule.archived
            case "Due": return rule.overdue
            case "Private": return rule.restricted
            case "Pinned": return rule.pinned && !rule.archived
            default: return !rule.archived
            }
        }.sorted { a,b in
            let first = policies[a.id.uuidString]?.pinned ?? false
            let second = policies[b.id.uuidString]?.pinned ?? false
            return first != second ? first : a.updatedAt > b.updatedAt
        }
        CompassList {
            HStack {
                Label("\(visible.count) shown",systemImage:"bookmark")
                Spacer()
                Button("Reset filters") { filter = "Active"; category = "All topics"; search = "" }
                    .buttonStyle(.bordered).disabled(filter == "Active" && category == "All topics" && search.isEmpty)
            }
            NavigationLink("Learn from saved chats") { ReviewedLearning() }
            Section("On this device") {
                Picker("Show", selection: $filter) {
                    ForEach(["Active", "Pinned", "Private", "Due", "Archive"], id: \.self) { Text($0) }
                }
                Picker("Topic", selection: $category) {
                    ForEach(["All topics"] + MemoryPolicy.categories, id: \.self) { Text($0) }
                }
                Text("Archived, private and overdue notes cannot be granted to Friday. These settings stay here. Sync and backups still include the notes.").font(.caption)
            }
            Section("\(visible.count) memories") {
                ForEach(visible) { note in
                    let rule = policies[note.id.uuidString] ?? MemoryPolicy()
                    Button { editor = note } label: {
                        VStack(alignment: .leading) {
                            Text(note.title).bold()
                            Text(rule.category + (rule.pinned ? " • Pinned" : "") + (rule.permitsGrant ? "" : " • AI blocked")).font(.caption)
                            if let review = rule.review {
                                Text("Review " + review.formatted()).font(.caption)
                            }
                            Text(note.content).lineLimit(3)
                        }
                    }
                }
            }
        }.pageIdentity("MemoryLearning").navigationTitle("Memory organizer")
        .searchable(text: $search)
        .orbitSheet(item: $editor) { note in
            MemoryPolicyEditor(note: note, policy: policies[note.id.uuidString] ?? MemoryPolicy())
        }
    }
}

private struct MemoryPolicyEditor: View {
    let note: CompassMemory
    @State var policy: MemoryPolicy
    init(note: CompassMemory, policy: MemoryPolicy) {
        self.note = note
        _policy = State(initialValue: policy)
    }
    @AppStorage("compass.memory.organization.v1") private var data = Data()
    @Environment(\.dismiss) private var dismiss
    @State private var error = ""
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                Label(policy.restricted ? "Private memory" : "Memory settings",systemImage:policy.restricted ? "lock" : "bookmark").font(.headline)
                Text(note.content).textSelection(.enabled).padding().compassCard().fridayLens()
                Picker("Topic", selection: $policy.category) {
                    ForEach(MemoryPolicy.categories, id: \.self) { Text($0) }
                }
                Toggle("Pin above recent notes", isOn: $policy.pinned)
                Toggle("Keep out of AI memory requests", isOn: $policy.restricted)
                Toggle("Move to archive", isOn: $policy.archived)
                VStack(alignment:.leading,spacing:10) {
                    Label("Review date",systemImage:"calendar.badge.clock").font(.headline)
                    if let date = policy.review {
                        DatePicker("Revisit", selection: Binding(get: { date }, set: { policy.review = $0 }))
                        Button("Mark reviewed and remove date") { policy.review = nil }
                    }
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack { ForEach([7,30,90], id: \.self) { days in
                        Button("Review in \(days) days") {
                            policy.review = Calendar.current.date(byAdding: .day, value: days, to: Date())
                        }
                    }
                    }.buttonStyle(.bordered) }
                    Text("Changing these settings revokes any current grant. You can grant access again in AI memory access.").font(.caption)
                }
                Button("Save settings") {
                    do {
                        var all = MemoryPolicy.read(data)
                        all[note.id.uuidString] = policy
                        let updated = try JSONEncoder().encode(all)
                        try VaultDisk.invalidateGrants([note.id])
                        data = updated
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
                .compassAction()
                if !error.isEmpty { Text(error) }
            }.padding()
            }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
            .pageIdentity("MemoryPolicyEditor").navigationTitle(note.title)
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}

private struct ReviewedLearning: View {
    @Environment(\.modelContext) private var db
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Chat archive" },
           sort: \DailyRecord.created, order: .reverse) private var chats: [DailyRecord]
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var notes: [CompassMemory]
    @State private var title = ""
    @State private var content = ""
    @State private var target: UUID?
    @State private var review: Edit?
    @State private var undo: Edit?
    @State private var message = ""
    @State private var query = ""

    private struct Edit: Identifiable {
        let id: UUID
        let previousTitle, previousBody: String
        let revision: Date
        let newTitle, newBody: String
    }

    private func turns(_ chat: DailyRecord) -> [String] {
        chat.note.components(separatedBy: "\n\n").compactMap { value in
            guard value.hasPrefix("user · ") else { return nil }
            return String(value.dropFirst("user · ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
    }

    var body: some View {
        CompassForm("ReviewedLearning",["Review saved conversations", "Review or correct a memory"]) {
            if !chats.isEmpty && !query.isEmpty {
                let count = chats.filter { $0.note.localizedCaseInsensitiveContains(query) }.count
                LabeledContent("Matching chats",value:count.formatted())
            }
            Section("Review saved conversations") {
                Text("Compass finds possible preferences in lines marked user. Verify the author and wording. Nothing is learned until you save a note.").font(.caption)
                TextField("Find a conversation", text: $query).guideField("Find a conversation",empty:query.isEmpty)
                ForEach(chats.filter { query.isEmpty || $0.note.localizedCaseInsensitiveContains(query) }.prefix(30)) { chat in
                    DisclosureGroup(chat.created.formatted()) {
                        let lines = turns(chat)
                        Button("Draft recap of last five requests") {
                            title = "Chat • " + chat.created.formatted()
                            content = lines.suffix(5).map { "• " + String($0.prefix(260)) }.joined(separator: "\n")
                            target = nil
                        }.disabled(lines.isEmpty)
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            let lower = line.lowercased()
                            if ["i prefer", "i like", "remember", "instead", "please call me", "actually", "i don't", "i want"].contains(where: { lower.contains($0) }) {
                                Button("Review • " + String(line.prefix(120))) {
                                    content = line
                                    title = "Preference"
                                    target = nil
                                }
                            }
                        }
                    }
                }
            }.id("Review saved conversations")
            Section("Review or correct a memory") {
                TextField("Title or preference topic", text: $title).guideField("Title or preference topic",empty:title.isEmpty)
                TextField("Reviewed wording", text: $content, axis: .vertical).lineLimit(2...10)
                Picker("Save as", selection: $target) {
                    Text("New memory").tag(nil as UUID?)
                    ForEach(notes) { note in Text(note.title + " • " + String(note.content.prefix(50))).tag(Optional(note.id)) }
                }
                if let note = notes.first(where: { $0.id == target }) {
                    Text("Current version").font(.caption)
                    Text(note.title + "\n" + note.content)
                }
                Button("Review changes") { prepare() }
                if undo != nil { Button("Undo last correction") { revert() } }
                Text("Replacing a memory revokes its AI permission. Undo expires when you leave or make another correction. Saved memories can sync.").font(.caption)
                if !message.isEmpty { Text(message) }
            }.id("Review or correct a memory")
        }.pageIdentity("ReviewedLearning").navigationTitle("Reviewed learning")
        .confirmationDialog("Save reviewed wording?", isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil } }),
                            titleVisibility: .visible, presenting: review) { edit in
            Button(edit.previousTitle.isEmpty ? "Save new memory" : "Replace existing memory") { apply(edit) }
        } message: { edit in Text(edit.newTitle + "\n" + edit.newBody) }
    }

    private func prepare() {
        let key = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, !body.isEmpty else { message = "Add a title and wording."; return }
        guard !notes.contains(where: { $0.id != target && $0.title.lowercased() == key.lowercased() && $0.content.lowercased() == body.lowercased() }) else {
            message = "This memory already exists."; return
        }
        let existing = notes.first { $0.id == target }
        guard target == nil || existing != nil else { message = "Choose a current memory."; return }
        review = Edit(id: existing?.id ?? UUID(), previousTitle: existing?.title ?? "", previousBody: existing?.content ?? "",
                      revision: existing?.updatedAt ?? .distantPast, newTitle: key, newBody: body)
    }

    private func apply(_ edit: Edit) {
        do {
            let now = Date()
            if edit.revision == .distantPast {
                db.insert(CompassMemory(id: edit.id, title: edit.newTitle, content: edit.newBody))
            } else {
                guard let note = notes.first(where: { $0.id == edit.id }), note.updatedAt == edit.revision else {
                    message = "Memory changed. Review again."; return
                }
                try VaultDisk.invalidateGrants([note.id])
                note.title = edit.newTitle
                note.content = edit.newBody
                note.updatedAt = now
            }
            try db.save()
            if edit.revision != .distantPast {
                undo = Edit(id: edit.id, previousTitle: edit.newTitle, previousBody: edit.newBody,
                            revision: now, newTitle: edit.previousTitle, newBody: edit.previousBody)
            }
            title = ""; content = ""; target = nil
            message = "Saved in Memory."
        } catch { db.rollback(); message = error.localizedDescription }
    }

    private func revert() {
        guard let edit = undo, let note = notes.first(where: { $0.id == edit.id }),
              note.updatedAt == edit.revision, note.title == edit.previousTitle, note.content == edit.previousBody else {
            message = "The corrected note changed. Undo was stopped."; return
        }
        do {
            try VaultDisk.invalidateGrants([note.id])
            note.title = edit.newTitle
            note.content = edit.newBody
            note.updatedAt = .now
            try db.save()
            undo = nil
            message = "Correction undone."
        } catch { db.rollback(); message = error.localizedDescription }
    }
}
