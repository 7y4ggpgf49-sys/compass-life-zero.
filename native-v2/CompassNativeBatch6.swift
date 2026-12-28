import SwiftUI
import SwiftData
import UIKit

struct CompassDiagnosticsView: View {
    @Query private var entries: [CompassEntry]

    private var invalidCount: Int {
        entries.filter {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            $0.title.count > 200 ||
            $0.details.count > 10_000 ||
            $0.category.count > 120 ||
            ($0.amount != nil && $0.amount?.isFinite != true)
        }.count
    }

    private var moduleSummary: String {
        CompassModuleCatalog.all.map { module in
            let count = entries.filter { $0.moduleID == module.id }.count
            return "\(module.name): \(count)"
        }.joined(separator: "\n")
    }

    private var diagnosticReport: String {
        [
            "Compass diagnostics",
            "App version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")",
            "Build: \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")",
            "Bundle: \(Bundle.main.bundleIdentifier ?? "Unknown")",
            "Device: \(UIDevice.current.model)",
            "iOS: \(UIDevice.current.systemVersion)",
            "Saved records: \(entries.count)",
            "Records flagged for review: \(invalidCount)",
            "",
            moduleSummary,
            "",
            "This report contains device/app metadata and record counts only. It excludes record titles, notes, amounts, credentials and vault contents."
        ].joined(separator: "\n")
    }

    var body: some View {
        List {
            Section("App and device") {
                LabeledContent("App version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                LabeledContent("Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "Unknown")
                LabeledContent("Device", value: UIDevice.current.model)
                LabeledContent("iOS version", value: UIDevice.current.systemVersion)
            }
            Section("Local data health") {
                LabeledContent("Saved records", value: entries.count.formatted())
                LabeledContent("Workspaces in use", value: Set(entries.map(\.moduleID)).count.formatted())
                LabeledContent("Records flagged for review", value: invalidCount.formatted())
                ForEach(CompassModuleCatalog.all) { module in
                    LabeledContent(module.name, value: entries.filter { $0.moduleID == module.id }.count.formatted())
                }
            }
            Section("Share diagnostics") {
                ShareLink(item: diagnosticReport) {
                    Label("Share privacy-safe diagnostic report", systemImage: "square.and.arrow.up")
                }
                Text("The report includes app/device metadata and record counts. It excludes private record contents and credentials.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Diagnostics")
    }
}
