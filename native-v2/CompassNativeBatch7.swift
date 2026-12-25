import SwiftUI
import SwiftData

struct CompassDataQualityView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [CompassEntry]
    @State private var status = ""

    private var knownModules: Set<String> { Set(CompassModuleCatalog.all.map(\.id)) }
    private var duplicateIDs: Int {
        let ids = entries.map(\.id)
        return ids.count - Set(ids).count
    }
    private var emptyTitles: Int { entries.filter { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count }
    private var longTitles: Int { entries.filter { $0.title.count > 200 }.count }
    private var longDetails: Int { entries.filter { $0.details.count > 10_000 }.count }
    private var badCategories: Int { entries.filter { $0.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.category.count > 120 }.count }
    private var unknownModules: Int { entries.filter { !knownModules.contains($0.moduleID) }.count }
    private var invalidAmounts: Int { entries.filter { $0.amount.map { !$0.isFinite } ?? false }.count }
    private var futureDates: Int { entries.filter { $0.createdAt > .now.addingTimeInterval(300) || $0.updatedAt > .now.addingTimeInterval(300) }.count }

    private var checks: [(String, Int, String)] {
        [
            ("Duplicate record IDs", duplicateIDs, "Repeated primary identifiers"),
            ("Empty titles", emptyTitles, "Titles containing only whitespace"),
            ("Oversized titles", longTitles, "Titles longer than 200 characters"),
            ("Oversized details", longDetails, "Details longer than 10,000 characters"),
            ("Invalid categories", badCategories, "Blank categories or categories over 120 characters"),
            ("Unknown workspaces", unknownModules, "Records outside the current workspace catalog"),
            ("Invalid amounts", invalidAmounts, "Non-finite financial values"),
            ("Future timestamps", futureDates, "Dates more than five minutes ahead")
        ]
    }

    private var report: String {
        (["Compass data quality report", "Records scanned: \(entries.count)", "Generated: \(Date.now.formatted())", ""] +
         checks.map { "\($0.0): \($0.1) | \($0.2)" } +
         ["", "This report contains counts only. No record contents are included."]).joined(separator: "\n")
    }

    var body: some View {
        List {
            Section("Scan summary") {
                LabeledContent("Records scanned", value: entries.count.formatted())
                LabeledContent("Checks with findings", value: checks.filter { $0.1 > 0 }.count.formatted())
                LabeledContent("Total findings", value: checks.reduce(0) { $0 + $1.1 }.formatted())
            }
            Section("Eight integrity checks") {
                ForEach(Array(checks.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top) {
                        Image(systemName: item.1 == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(item.1 == 0 ? .green : .orange)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.0).font(.headline)
                            Text(item.2).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(item.1.formatted()).font(.headline).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section("Export") {
                ShareLink(item: report) {
                    Label("Share data quality report", systemImage: "square.and.arrow.up")
                }
                Text("Only check names, finding counts and scan metadata are shared.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Data safety") {
                Label("Scan is read-only", systemImage: "lock")
                Text("No records are changed or deleted by this scan. Review findings in Data Audit before taking action.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Data quality")
        .overlay(alignment: .bottom) {
            if !status.isEmpty {
                Text(status).font(.caption).padding().background(.thinMaterial, in: Capsule()).padding()
            }
        }
    }
}
