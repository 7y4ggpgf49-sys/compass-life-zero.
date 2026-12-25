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
