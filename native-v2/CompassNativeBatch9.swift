import SwiftUI
import SwiftData

struct CompassRecurringBillView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var title = ""
    @State private var amount = ""
    @State private var frequency = "Monthly"
    @State private var firstDue = Calendar.current.date(byAdding: .month, value: 1, to: .now) ?? .now
    @State private var status = "Recurring rules generate local bill records when their due dates arrive."
    @State private var generatedCount = 0

    private var rules: [CompassEntry] {
        all.filter { $0.moduleID == "money" && $0.category == "RecurringBillRule" }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        List {
            Section("New recurring bill") {
                TextField("Bill name", text: $title)
                TextField("Amount", text: $amount).keyboardType(.decimalPad)
                Picker("Repeat", selection: $frequency) {
                    Text("Weekly").tag("Weekly")
                    Text("Monthly").tag("Monthly")
                    Text("Yearly").tag("Yearly")
                }
                DatePicker("First due date", selection: $firstDue, displayedComponents: .date)
                Button("Save recurring rule") { addRule() }
                    .disabled(cleanTitle.isEmpty || parsedAmount == nil || (parsedAmount ?? 0) <= 0)
            }
            Section("Active recurring rules") {
                if rules.isEmpty {
                    ContentUnavailableView("No recurring bills", systemImage: "repeat",
                        description: Text("Add a bill above. Compass creates local bill entries on or after each due date."))
                }
                ForEach(rules) { rule in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(rule.title).font(.headline)
                            Spacer()
                            Text((rule.amount ?? 0).formatted(.currency(code: currency)))
                        }
                        let parts = rule.details.components(separatedBy: "|")
                        Text(parts.count > 1 ? "Next due \(displayDate(parts[1])) · \(parts[0])" : "Schedule needs repair")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        Button("Delete rule", role: .destructive) { try? CompassDeletionService.delete([rule], from: context) }
                    }
                }
            }
            Section("Generation status") {
                Text(status)
                Text("\(generatedCount) bill record(s) generated during this refresh.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Check due bills") { generateDueBills() }
            }
            Section {
                Text("Rules and generated bills stay in local SwiftData. Generation is checked when this screen opens or when you tap Check due bills. iOS background execution is not promised. Review generated bills before paying them.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Recurring bills")
        .onAppear { generateDueBills() }
    }

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var parsedAmount: Double? { Double(amount.replacingOccurrences(of: ",", with: "")) }
    private var currency: String { Locale.current.currency?.identifier ?? "USD" }

    private func addRule() {
        guard let value = parsedAmount, value.isFinite, value > 0, value < 1_000_000_000,
              !cleanTitle.isEmpty, cleanTitle.count <= 160 else { return }
        let due = ISO8601DateFormatter().string(from: firstDue)
        context.insert(CompassEntry(moduleID: "money", title: cleanTitle,
                                    details: "\(frequency)|\(due)", category: "RecurringBillRule",
                                    amount: value))
        title = ""
        amount = ""
        status = "Recurring bill rule saved on this iPhone."
    }

    private func generateDueBills() {
        let now = Date.now
        let formatter = ISO8601DateFormatter()
        var total = 0
        for rule in rules {
            let parts = rule.details.components(separatedBy: "|")
            guard parts.count == 2,
                  let nextDate = formatter.date(from: parts[1]),
                  let component = calendarComponent(parts[0]) else { continue }
            var due = nextDate
            var generatedForRule = 0
            while due <= now && generatedForRule < 24 {
                let occurrence = formatter.string(from: due)
                let marker = "Occurrence: \(occurrence)"
                let alreadyExists = all.contains {
                    $0.moduleID == "money" && $0.category == "Bill" &&
                    $0.details.contains("Rule: \(rule.id.uuidString)") &&
                    $0.details.contains(marker)
                }
                if !alreadyExists {
                    let detail = "Due: \(due.formatted(date: .abbreviated, time: .omitted))\nRule: \(rule.id.uuidString)\n\(marker)"
                    context.insert(CompassEntry(moduleID: "money", title: rule.title,
                                                details: detail, category: "Bill", amount: rule.amount))
                    total += 1
                }
                guard let following = Calendar.current.date(byAdding: component, value: 1, to: due),
                      following > due else { break }
                due = following
                generatedForRule += 1
            }
            if due != nextDate {
                rule.details = "\(parts[0])|\(formatter.string(from: due))"
                rule.updatedAt = .now
            }
        }
        try? context.save()
        generatedCount = total
        status = total == 0 ? "No new bills were due. Existing records were left unchanged." :
            "Generated \(total) due bill record(s). Review them in Money before paying."
    }

    private func calendarComponent(_ value: String) -> Calendar.Component? {
        switch value {
        case "Weekly": return .weekOfYear
        case "Monthly": return .month
        case "Yearly": return .year
        default: return nil
        }
    }

    private func displayDate(_ value: String) -> String {
        guard let date = ISO8601DateFormatter().date(from: value) else { return "Unknown date" }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}
