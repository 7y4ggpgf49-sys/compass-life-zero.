import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct LedgerImport: View {
    @Environment(\.modelContext) private var context
    @State private var picking = false
    @State private var pending: [LedgerEntry] = []
    @State private var message = ""
    @State private var duplicates = 0
    @State private var loading = false
    @State private var sign = 0

    var body: some View {
        CompassList {
            Section("Local transaction import") {
                Text("Choose a UTF-8 CSV with Date or Transaction Date, Description or Merchant, and Amount. Other columns are ignored. Use YYYY-MM-DD or MM/DD/YYYY and signed USD. Check the signs before saving, especially for transfers. Negative amounts are expenses. Up to 2,000 rows and 1 MB.")
                Text("2026-03-02,Coffee,-3.50").font(.caption.monospaced())
                Button("Choose CSV") { picking = true }.disabled(loading)
                if loading { ProgressView() }
                if !message.isEmpty { Text(message) }
            }
            if !pending.isEmpty {
                Section("Review before saving") {
                    Text("Skipped \(duplicates) matches by day, description and amount. Add identical purchases manually in Daily log.")
                    LabeledContent("Net", value: (Double(pending.reduce(0) { $0 + $1.cents }) / 100).formatted(.currency(code: "USD")))
                    Button("Save \(pending.count) to Daily log") { commit() }
                    Button("Cancel", role: .cancel) { pending = [] }
                }
                Picker("Inspect transactions",selection:$sign) {
                    Text("All").tag(0)
                    Text("Outflow").tag(1)
                    Text("Inflow").tag(2)
                }.pickerStyle(.segmented)
                let subset = pending.filter { sign == 0 || (sign == 1 ? $0.cents < 0 : $0.cents > 0) }
                if sign != 0 {
                    LabeledContent("Visible subtotal",value:(Double(subset.reduce(0) { $0 + $1.cents }) / 100).formatted(.currency(code:"USD")))
                    Text("This filter only changes the preview. Save includes every reviewed row.").font(.footnote)
                }
                ForEach(subset, id: \.self) { entry in
                    VStack(alignment: .leading) {
                        Text(entry.description)
                        Text(entry.day.formatted(date: .abbreviated, time: .omitted) + "  " +
                             (Double(entry.cents) / 100).formatted(.currency(code: "USD")))
                    }
                }
            }
        }
        .pageIdentity("LedgerImport").navigationTitle("Reconcile CSV")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
            pending = []
            message = ""
            loading = true
            Task {
                defer { loading = false }
                do {
                    let url = try result.get()
                    let rows = try await Self.read(url)
                    pending = try unique(rows)
                    duplicates = rows.count - pending.count
                    if pending.isEmpty { message = "All rows match existing entries." }
                } catch { message = error.localizedDescription }
            }
        }
    }

    nonisolated private static func read(_ url: URL) async throws -> [LedgerEntry] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try LedgerEntry.parse(file.read(upToCount: 1_000_001) ?? Data())
    }

    private func unique(_ entries: [LedgerEntry]) throws -> [LedgerEntry] {
        let rows = try context.fetch(FetchDescriptor<DailyRecord>(
            predicate: #Predicate { $0.category == "Income" || $0.category == "Expense" }))
        var seen = Set(rows.map {
            LedgerEntry(day: Calendar.current.startOfDay(for: $0.created), description: $0.note,
                        cents: $0.category == "Expense" ? -$0.amount : $0.amount)
        })
        return entries.filter { seen.insert($0).inserted }
    }

    private func commit() {
        do {
            let fresh = try unique(pending)
            guard fresh == pending else {
                pending = []
                message = "The ledger changed. Choose the file again to review."
                return
            }
            let batch = ModelContext(context.container)
            for entry in fresh {
                let row = DailyRecord(entry.cents < 0 ? "Expense" : "Income", entry.description, abs(entry.cents))
                row.created = entry.day
                batch.insert(row)
            }
            try batch.save()
            message = "Saved \(fresh.count) entries."
            pending = []
        } catch { message = error.localizedDescription }
    }
}
