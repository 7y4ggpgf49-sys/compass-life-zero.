import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ArchiveImport: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @State private var picker = false
    @State private var file: Data?
    @State private var passphrase = ""
    @State private var preview: CompassArchive?
    @State private var status = ""
    @State private var busy = false
    @State private var generation = UUID()
    var body: some View {
        CompassForm {
            Section("Encrypted Compass JSON") {
                Text("Verification runs on this phone. Keep the original file for attachments, preferences and other records outside this import.")
                Button("Choose backup") { picker = true }
                if file != nil {
                    SecureField("Original passphrase",text:$passphrase)
                    Button("Verify on iPhone") { verify() }.disabled(passphrase.isEmpty)
                }
                Text(status)
            }
            if let preview {
                Section("Review before adding") {
                    Text("\(preview.tasks.count) tasks · \(preview.goals.count) goals · \(preview.compass?.memories?.count ?? 0) memories")
                    Text("\(preview.logs?.count ?? 0) logs · \(preview.bills?.count ?? 0) bills · \(preview.chat?.count ?? 0) chat messages")
                    Text("Logs, bills and read-only chat history stay local. Numeric log quantities round to whole units. Chat history is never forwarded to AI.")
                    Text("Existing IDs are skipped. Date-only tasks use 9 AM local time. Goal progress appears in the details. New goals with a date and supported whole numbers also get a local progress tracker. Encrypted sync includes tasks, goals and memories.")
                    Button("Add missing records") {
                        do {
                            if context.hasChanges { try context.save() }
                            let count = try preview.insert(into:context.container,beforeSave:{ db,goals,memories in
                                let n = try preview.insertHistory(in:db,newGoals:goals)
                                try VaultDisk.invalidateGrants(memories)
                                return n
                            })
                            status = "Added \(count) records."
                            self.preview = nil
                        } catch { status = "Import failed. Check the backup format." }
                    }
                    Button("Discard preview",role:.cancel) { self.preview = nil }
                }
            }
        }.disabled(busy).pageIdentity("ArchiveImport").navigationTitle("Import backup")
        .privacySensitive()
        .onChange(of:phase) { _,phase in if phase == .background { generation = UUID(); passphrase = ""; file = nil; preview = nil } }
        .onDisappear { generation = UUID(); passphrase = ""; file = nil; preview = nil }
        .fileImporter(isPresented:$picker,allowedContentTypes:[.json]) { result in
            file = nil
            preview = nil
            passphrase = ""
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                guard let data = try handle.read(upToCount:4_500_001), data.count <= 4_500_000 else { throw CocoaError(.fileReadTooLarge) }
                file = data
                status = "Ready to verify."
            } catch { status = "Choose a Compass JSON backup up to 4.5 MB." }
        }
    }
    private func verify() {
        guard let file, !busy else { return }
        let password = passphrase
        let token = generation
        passphrase = ""
        busy = true
        status = "Verifying…"
        Task {
            defer { busy = false }
            do {
                let archive = try await Task.detached { try CompassArchive.open(file,password:password) }.value
                guard generation == token else { return }
                self.file = nil
                preview = archive
                status = "Verified. No changes yet."
            } catch { status = "Check the passphrase and backup format." }
        }
    }
}

extension CompassArchive {
    @MainActor func insertHistory(in db: ModelContext,newGoals:Set<UUID>) throws -> Int {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = Calendar(identifier: .gregorian)
        parser.dateFormat = "yyyy-MM-dd"
        func day(_ value: String) throws -> Date {
            guard let date = parser.date(from: value), parser.string(from: date) == value else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return date
        }
        func scaled(_ value: Double, by factor: Double) throws -> Int {
            guard value.isFinite, abs(value) <= 10_000_000 else { throw CocoaError(.fileReadCorruptFile) }
            return Int((value * factor).rounded())
        }
        var seen = Set(try db.fetch(FetchDescriptor<DailyRecord>()).compactMap(\.sourceID))
        var existing = Set(try db.fetch(FetchDescriptor<CompassBill>()).map(\.id))
        var added = 0
        var metrics = Set(try db.fetch(FetchDescriptor<GoalMetric>()).map(\.goalID))
        for goal in goals where newGoals.contains(goal.id) {
            guard let date = goal.date, !date.isEmpty, let values = goal.nativeCounts,
                  metrics.insert(goal.id).inserted else { continue }
            db.insert(GoalMetric(goalID:goal.id,target:values.target,achieved:values.achieved,
                                 unit:"units",deadline:try day(date)))
            added += 1
        }
        for log in logs ?? [] where seen.insert("web:" + log.id).inserted {
            // A web extension must never supply a native automation or sealed-note category.
            let label = LifeModules.categories[log.type] ?? ("Web log · " + log.type)
            let cash = ["vehicle","expense","travel","inventory","income"].contains(log.type)
            let hours = ["sleep","work"].contains(log.type)
            var fields = [log.note, log.category, log.focus].compactMap { $0 }
            if cash && !["expense","income"].contains(log.type) { fields.insert(label, at: 0) }
            for (key,quantity) in [("Calories",log.calories),("Carbs g",log.carbs),("Fat g",log.fat),("Stress",log.stress),("Energy",log.energy)] {
                if let quantity { fields.append(key + " " + quantity.formatted()) }
            }
            let amount = try scaled(log.amount ?? 0, by: cash ? 100 : hours ? 60 : 1)
            let entry = DailyRecord(cash && log.type != "income" && log.type != "inventory" ? "Expense" : label, fields.joined(separator: " · "), amount)
            entry.sourceID = "web:" + log.id
            entry.created = try day(log.date)
            db.insert(entry)
            added += 1
        }
        for bill in bills ?? [] where existing.insert(bill.id).inserted {
            let cents = try scaled(bill.amount, by: 100)
            guard cents > 0, (1...31).contains(bill.anchor ?? 1),
                  ["once","weekly","biweekly","monthly"].contains(bill.repeat ?? "once") else { throw CocoaError(.fileReadCorruptFile) }
            let paid = try bill.actualPaid.map { try scaled($0, by: 100) }
            db.insert(CompassBill(id: bill.id, title: bill.title, cents: cents, due: try day(bill.date),
                                  frequency: bill.repeat ?? "once", anchor: bill.anchor, category: bill.category ?? "Bills & utilities",
                                  paid: bill.paid ?? false, paidDate: try bill.paidDate.map(day), actualPaid: paid))
            added += 1
        }
        let previous = Set(try db.fetch(FetchDescriptor<DailyRecord>(predicate: #Predicate { $0.category == "Chat archive" })).map(\.note))
        let transcript = (chat ?? []).map { $0.role + " · " + $0.text }.joined(separator: "\n\n")
        if !transcript.isEmpty && !previous.contains(transcript) {
            db.insert(DailyRecord("Chat archive", transcript, 0))
            added += 1
        }
        return added
    }
}
