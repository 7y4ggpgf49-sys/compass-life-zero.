import SwiftUI
import SwiftData

struct CompassDataAuditView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CompassEntry.updatedAt, order: .reverse) private var entries: [CompassEntry]
    @State private var search = ""
    @State private var module = "All"
    @State private var showDeleteConfirmation = false
    @State private var status = ""

    private var duplicates: [[CompassEntry]] {
        let grouped = Dictionary(grouping: entries) { "\($0.moduleID)|\($0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())" }
        return grouped.values.filter { $0.count > 1 && !$0[0].title.isEmpty }
    }
    private var invalid: [CompassEntry] {
        entries.filter { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.title.count > 200 || $0.details.count > 10_000 || $0.category.count > 120 || ($0.amount != nil && $0.amount?.isFinite != true) }
    }
    private var visible: [CompassEntry] {
        entries.filter { (module == "All" || $0.moduleID == module) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.details.localizedCaseInsensitiveContains(search)) }
    }
    private var moduleCounts: [(String, Int)] {
        Dictionary(grouping: entries, by: \.moduleID).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        List {
            Section("Health summary") {
                LabeledContent("Total records", value: entries.count.formatted())
                LabeledContent("Potential duplicate groups", value: duplicates.count.formatted())
                LabeledContent("Records needing review", value: invalid.count.formatted())
                LabeledContent("Oldest record", value: entries.map(\.createdAt).min()?.formatted(date: .abbreviated, time: .omitted) ?? "None")
                LabeledContent("Newest update", value: entries.map(\.updatedAt).max()?.formatted(date: .abbreviated, time: .omitted) ?? "None")
            }
            Section("Workspace distribution") {
                ForEach(moduleCounts, id: \.0) { row in
                    LabeledContent(row.0.capitalized, value: row.1.formatted())
                }
            }
            Section("Find records") {
                TextField("Search records", text: $search)
                Picker("Workspace", selection: $module) {
                    Text("All").tag("All")
                    ForEach(CompassModuleCatalog.all) { Text($0.name).tag($0.id) }
                }
                Text("\(visible.count) records match")
                ForEach(visible.prefix(100)) { entry in
                    VStack(alignment: .leading) {
                        Text(entry.title.isEmpty ? "(Untitled record)" : entry.title).font(.headline)
                        Text("\(entry.moduleID) · \(entry.updatedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Duplicate review") {
                if duplicates.isEmpty { Text("No title duplicates detected.") .foregroundStyle(.secondary) }
                ForEach(Array(duplicates.prefix(30).enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group[0].title).font(.headline)
                        Text("\(group.count) records in \(group[0].moduleID)")
                        Text("Compare details and dates before removing anything.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Invalid record review") {
                ForEach(invalid.prefix(50)) { entry in
                    VStack(alignment: .leading) {
                        Text(entry.title.isEmpty ? "(Untitled)" : entry.title)
                        Text("Review title, details, category or amount limits.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("No records are changed automatically.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Maintenance") {
                Button("Delete invalid records", role: .destructive) { showDeleteConfirmation = true }
                    .disabled(invalid.isEmpty)
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Data audit")
        .confirmationDialog("Delete all \(invalid.count) flagged records?", isPresented: $showDeleteConfirmation) {
            Button("Delete flagged records", role: .destructive) {
                do {
                    try CompassDeletionService.delete(invalid, from: context)
                    status = "Deleted flagged records."
                } catch {
                    status = "Delete failed. Review storage and retry."
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This action is permanent on this device. Export a backup first.") }
    }
}
