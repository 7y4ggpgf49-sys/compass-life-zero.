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
    @Query(filter:#Predicate<DailyRecord> { $0.category == "CSV review" },sort:\DailyRecord.created,order:.reverse) private var reviews:[DailyRecord]
    @State private var skipped:[LedgerEntry] = []
    @State private var undo:[PersistentIdentifier:LedgerEntry] = [:]
    @State private var undoConfirm = false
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
            reviewHistory
            previewRows
        }
        .pageIdentity("LedgerImport").navigationTitle("Reconcile CSV")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
            pending = []
            skipped = []
            message = ""
            loading = true
            Task {
                defer { loading = false }
                do {
                    let url = try result.get()
                    let rows = try await Self.read(url)
                    pending = try unique(rows,preview:true)
                    duplicates = rows.count - pending.count
                    if pending.isEmpty { message = "All rows match existing entries." }
                } catch { message = error.localizedDescription }
            }
        }
    }

    private func description(_ row:LedgerEntry) -> String {
        let value = (Decimal(row.cents)/100).formatted(.currency(code:"USD"))
        return row.day.formatted(date:.abbreviated,time:.omitted)+" • "+row.description+" • "+value
    }

    @ViewBuilder private var reviewHistory:some View {
        if !undo.isEmpty {
            Button("Undo last import",role:.destructive) { undoConfirm = true }
                .confirmationDialog("Remove the unchanged rows from this import?",isPresented:$undoConfirm) {
                    Button("Undo import",role:.destructive) { undoImport() }
                }
        }
        if !skipped.isEmpty {
            DisclosureGroup("Review duplicate candidates • \(skipped.count)") {
                ForEach(Array(skipped.enumerated()),id:\.offset) { _,row in
                    Text(description(row))
                }
            }
        }
        if !reviews.isEmpty {
            DisclosureGroup("Import history") {
                ForEach(reviews.prefix(30)) { row in Text(row.created.formatted()+" • "+row.note) }
            }
        }
    }

    @ViewBuilder private var previewRows:some View {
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
                    Button("Exclude from import") { pending.removeAll { $0 == entry } }.buttonStyle(.borderless)
                    Text(entry.day.formatted(date: .abbreviated, time: .omitted) + "  " +
                         (Double(entry.cents) / 100).formatted(.currency(code: "USD")))
                }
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

    private func unique(_ entries: [LedgerEntry],preview:Bool = false) throws -> [LedgerEntry] {
        let rows = try context.fetch(FetchDescriptor<DailyRecord>(
            predicate: #Predicate { $0.category == "Income" || $0.category == "Expense" }))
        var seen = Set(rows.map {
            LedgerEntry(day: Calendar.current.startOfDay(for: $0.created), description: $0.note,
                        cents: $0.category == "Expense" ? -$0.amount : $0.amount).matchKey
        })
        return entries.filter { entry in
            let fresh = seen.insert(entry.matchKey).inserted
            if preview && !fresh { skipped.append(entry) }
            return fresh
        }
    }

    private func undoImport() {
        let db = ModelContext(context.container)
        do {
            let entries = try db.fetch(FetchDescriptor<DailyRecord>()).filter { undo[$0.persistentModelID] != nil }
            guard entries.count == undo.count,entries.allSatisfy({ row in
                guard let original = undo[row.persistentModelID] else { return false }
                return row.logSyncID == nil && row.sourceID == nil && original.day == row.created && original.description == row.note &&
                    abs(original.cents) == row.amount && row.category == (original.cents < 0 ? "Expense" : "Income")
            }) else { message = "Some rows were edited, removed or synced. Nothing was deleted."; return }
            for row in entries { db.delete(row) }
            db.insert(DailyRecord("CSV review","Undid \(entries.count) entries",0))
            try db.save()
            undo = [:]
            message = "Import undone."
        } catch { message = error.localizedDescription }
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
            var inserted:[DailyRecord] = []
            for entry in fresh {
                let row = DailyRecord(entry.cents < 0 ? "Expense" : "Income", entry.description, abs(entry.cents))
                row.created = entry.day
                batch.insert(row)
                inserted.append(row)
            }
            batch.insert(DailyRecord("CSV review","Saved \(fresh.count) • skipped \(duplicates) duplicates",0))
            try batch.save()
            undo = Dictionary(zip(inserted.map(\.persistentModelID),fresh),uniquingKeysWith:{ a,_ in a })
            message = "Saved \(fresh.count) entries."
            pending = []
        } catch { message = error.localizedDescription }
    }
}
