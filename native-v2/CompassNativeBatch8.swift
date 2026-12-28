import SwiftUI
import SwiftData
import UniformTypeIdentifiers

enum CompassMoneyCSVImporter {
    struct Outcome {
        let inserted: Int
        let skipped: Int
        let invalid: Int
    }

    static func importFile(_ data: Data, into context: ModelContext) throws -> Outcome {
        guard data.count <= 10_000_000, let source = String(data: data, encoding: .utf8) else {
            throw ImportError.invalidFile
        }
        let rows = parse(source)
        guard let header = rows.first?.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }),
              header == ["date", "type", "description", "amount", "details"],
              rows.count <= 50_001 else {
            throw ImportError.invalidFormat
        }

        let existing = try context.fetch(FetchDescriptor<CompassEntry>())
            .filter { $0.moduleID == "money" && ($0.category == "Income" || $0.category == "Expense") }
        var signatures = Set(existing.map(signature))
        var inserted = 0
        var skipped = 0
        var invalid = 0
        let formatter = ISO8601DateFormatter()

        for row in rows.dropFirst() {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) { continue }
            guard row.count == 5 else { invalid += 1; continue }
            let dateText = row[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let type = row[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let title = row[2].trimmingCharacters(in: .whitespacesAndNewlines)
            let details = row[4]
            guard let date = formatter.date(from: dateText),
                  type == "Income" || type == "Expense",
                  !title.isEmpty, title.count <= 500, details.count <= 12_000,
                  let amount = Double(row[3].trimmingCharacters(in: .whitespacesAndNewlines)),
                  amount.isFinite, amount > 0, amount < 1_000_000_000 else {
                invalid += 1
                continue
            }
            let entry = CompassEntry(moduleID: "money", title: title, details: details,
                                     category: type, amount: amount)
            entry.createdAt = date
            entry.updatedAt = date
            let key = signature(entry)
            guard !signatures.contains(key) else { skipped += 1; continue }
            signatures.insert(key)
            context.insert(entry)
            inserted += 1
        }
        try context.save()
        return Outcome(inserted: inserted, skipped: skipped, invalid: invalid)
    }

    private static func signature(_ entry: CompassEntry) -> String {
        let transaction = CompassFinancialTransaction(
            date: entry.createdAt,
            title: entry.title,
            amount: Decimal(entry.amount ?? 0),
            account: entry.details,
            externalID: nil
        )
        return entry.category + "|" + CompassFinancialReconciliation.fingerprint(transaction)
    }

    // RFC 4180-style quoted fields, including commas and line breaks inside quotes.
    private static func parse(_ source: String) -> [[String]] {
        let characters = Array(source)
        let quote = Character(UnicodeScalar(34)!)
        let comma = Character(UnicodeScalar(44)!)
        let lineFeed = Character(UnicodeScalar(10)!)
        let carriageReturn = Character(UnicodeScalar(13)!)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if quoted {
                if character == quote {
                    if index + 1 < characters.count && characters[index + 1] == quote {
                        field.append(quote)
                        index += 1
                    } else {
                        quoted = false
                    }
                } else {
                    field.append(character)
                }
            } else if character == quote && field.isEmpty {
                quoted = true
            } else if character == comma {
                row.append(field)
                field = ""
            } else if character == lineFeed || character == carriageReturn {
                row.append(field)
                rows.append(row)
                row = []
                field = ""
                if character == carriageReturn && index + 1 < characters.count && characters[index + 1] == lineFeed {
                    index += 1
                }
            } else {
                field.append(character)
            }
            index += 1
        }
        guard !quoted else { return [] }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }

    enum ImportError: Error {
        case invalidFile
        case invalidFormat
    }
}

struct CompassMoneyImportView: View {
    @Environment(\.modelContext) private var context
    @State private var importing = false
    @State private var status = "Import a Compass Money CSV export. Matching transactions are skipped."
    @State private var resultSummary = ""

    var body: some View {
        List {
            Section("Import transactions") {
                Button {
                    importing = true
                } label: {
                    Label("Choose CSV file", systemImage: "doc.badge.arrow.up")
                }
                Text("UTF-8 Compass CSV columns: Date, Type, Description, Amount and Details. Maximum file size 10 MB and 50,000 data rows.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Import result") {
                Text(status)
                if !resultSummary.isEmpty {
                    Text(resultSummary).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Data handling") {
                Text("Only Income and Expense rows are imported. Dates, descriptions, amounts and details stay on this iPhone. Invalid rows are skipped. Matching transactions are not duplicated. No bank or payment provider is connected.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Import transactions")
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [.commaSeparatedText, .plainText],
                      allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url, options: [.mappedIfSafe])
                let outcome = try CompassMoneyCSVImporter.importFile(data, into: context)
                status = "CSV import finished."
                resultSummary = "Added: \(outcome.inserted). Duplicates skipped: \(outcome.skipped). Invalid rows skipped: \(outcome.invalid)."
            } catch {
                status = "Import failed. Choose a valid UTF-8 Compass Money CSV export."
                resultSummary = "No remote transfer was attempted."
            }
        }
    }
}


struct CompassMoneyReconciliationView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CompassEntry.createdAt, order: .reverse) private var entries: [CompassEntry]
    @State private var pendingDelete: CompassEntry?
    @State private var status = "Exact matches are grouped for manual review. Nothing is removed automatically."

    private var duplicateGroups: [[CompassEntry]] {
        let transactions = entries.filter {
            $0.moduleID == "money" && ($0.category == "Income" || $0.category == "Expense")
        }
        let groups = Dictionary(grouping: transactions, by: signature)
        return groups.values.filter { $0.count > 1 }.map { $0.sorted { $0.createdAt < $1.createdAt } }
            .sorted { ($0.first?.createdAt ?? .distantPast) > ($1.first?.createdAt ?? .distantPast) }
    }

    private func signature(_ entry: CompassEntry) -> String {
        let item = CompassFinancialTransaction(
            date: entry.createdAt,
            title: entry.title,
            amount: Decimal(entry.amount ?? 0),
            account: entry.details,
            externalID: nil
        )
        return entry.category + "|" + CompassFinancialReconciliation.fingerprint(item)
    }

    var body: some View {
        List {
            Section("Review possible duplicates") {
                Text("Only exact matches on transaction type, timestamp, description, amount and details are grouped. Review each group before removing a duplicate.")
                    .font(.footnote).foregroundStyle(.secondary)
                if duplicateGroups.isEmpty {
                    ContentUnavailableView("No exact duplicates found", systemImage: "checkmark.circle",
                                           description: Text("Imported and manually entered transactions are currently unique by the matching rule."))
                }
            }
            ForEach(Array(duplicateGroups.enumerated()), id: \.offset) { index, group in
                Section("Match group \(index + 1)") {
                    ForEach(group) { entry in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(entry.title).font(.headline)
                                Spacer()
                                Text((entry.amount ?? 0).formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")))
                                    .monospacedDigit()
                            }
                            Text("\(entry.category) • \(entry.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                            if !entry.details.isEmpty {
                                Text(entry.details).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Button("Remove this duplicate", role: .destructive) {
                                pendingDelete = entry
                            }
                            .font(.caption)
                        }
                    }
                }
            }
            Section("Review status") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                Text("Compass never deletes a transaction during import or automatic matching. Choose a specific row above to remove it from this iPhone.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Reconciliation")
        .confirmationDialog("Remove selected transaction?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Remove transaction", role: .destructive) {
                guard let entry = pendingDelete else { return }
                do {
                    try CompassDeletionService.delete([entry], from: context)
                    status = "Selected transaction removed from this iPhone."
                } catch {
                    status = "Could not save the transaction removal."
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("This action removes only the selected local record. It does not change any bank account.")
        }
    }
}
