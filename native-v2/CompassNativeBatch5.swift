import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct CompassCSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText, .plainText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct CompassMoneyReportView: View {
    @Query(sort: \CompassEntry.createdAt, order: .reverse) private var entries: [CompassEntry]
    @State private var period = "This month"
    @State private var exporting = false
    @State private var document = CompassCSVDocument(text: "")
    @State private var status = ""

    private var rows: [CompassEntry] {
        let all = entries.filter { $0.moduleID == "money" && ($0.category == "Income" || $0.category == "Expense") }
        guard period != "This month", let start = Calendar.current.dateInterval(of: .year, for: .now)?.start else {
            if period == "All time" { return all }
            let start = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .distantPast
            return all.filter { $0.createdAt >= start }
        }
        return all.filter { $0.createdAt >= start }
    }
    private var income: Double { rows.filter { $0.category == "Income" }.compactMap(\.amount).reduce(0, +) }
    private var expenses: Double { rows.filter { $0.category == "Expense" }.compactMap(\.amount).reduce(0, +) }
    private var monthForecast: (income: Double, expenses: Double)? {
        guard period == "This month",
              let interval = Calendar.current.dateInterval(of: .month, for: .now) else { return nil }
        let elapsed = Calendar.current.dateComponents([.day], from: interval.start, to: .now).day ?? 0
        let total = Calendar.current.dateComponents([.day], from: interval.start, to: interval.end).day ?? 0
        guard total > 0 else { return nil }
        let elapsedDays = Double(min(total, max(1, elapsed + 1)))
        let totalDays = Double(total)
        return (
            income: income / elapsedDays * totalDays,
            expenses: expenses / elapsedDays * totalDays
        )
    }
    private var categories: [(String, Double)] {
        Dictionary(grouping: rows.filter { $0.category == "Expense" }, by: { $0.details.replacingOccurrences(of: "Category: ", with: "") })
            .map { ($0.key, $0.value.compactMap(\.amount).reduce(0, +)) }.sorted { $0.1 > $1.1 }
    }
    var body: some View {
        List {
            Section("Report period") {
                Picker("Period", selection: $period) {
                    Text("This month").tag("This month")
                    Text("This year").tag("This year")
                    Text("All time").tag("All time")
                }.pickerStyle(.segmented)
                LabeledContent("Income", value: income.formatted(.currency(code: currency)))
                LabeledContent("Expenses", value: expenses.formatted(.currency(code: currency)))
                LabeledContent("Net", value: (income - expenses).formatted(.currency(code: currency)))
                LabeledContent("Transactions", value: rows.count.formatted())
            }
            if let forecast = monthForecast {
                Section("Month-end forecast") {
                    LabeledContent("Projected income", value: forecast.income.formatted(.currency(code: currency)))
                    LabeledContent("Projected expenses", value: forecast.expenses.formatted(.currency(code: currency)))
                    LabeledContent("Projected net", value: (forecast.income - forecast.expenses).formatted(.currency(code: currency)))
                    Text("Estimate uses the average daily income and spending recorded so far this calendar month. It is a projection, not a bank balance or guaranteed outcome.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Expense categories") {
                if categories.isEmpty { Text("No expenses in this period.").foregroundStyle(.secondary) }
                ForEach(Array(categories.enumerated()), id: \.offset) { index, item in
                    HStack {
                        Text(item.0.isEmpty ? "Uncategorized" : item.0)
                        Spacer()
                        Text(item.1.formatted(.currency(code: currency)))
                        Text("#\(index + 1)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Export") {
                Button {
                    document = CompassCSVDocument(text: csv)
                    exporting = true
                } label: { Label("Export transactions as CSV", systemImage: "square.and.arrow.up") }
                .disabled(rows.isEmpty)
                Text(status).font(.caption).foregroundStyle(.secondary)
                Text("CSV contains transaction descriptions, dates, types, amounts and category notes. The exported file is not encrypted.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Money report")
        .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText, defaultFilename: "Compass-money-report") { result in
            switch result {
            case .success:
                status = "CSV export completed."
            case .failure:
                status = "CSV export failed or was cancelled."
            }
        }
    }
    private var currency: String { Locale.current.currency?.identifier ?? "USD" }
    private var csv: String {
        let header = "Date,Type,Description,Amount,Details"
        let lines = rows.map { row in
            [row.createdAt.ISO8601Format(), row.category, row.title, String(row.amount ?? 0), row.details]
                .map { "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" }
                .joined(separator: ",")
        }
        return ([header] + lines).joined(separator: "\n")
    }
}

private extension Result {
    func fold<T>(success: (Success) -> T, failure: (Failure) -> T) -> T {
        switch self { case .success(let value): return success(value); case .failure(let error): return failure(error) }
    }
}
