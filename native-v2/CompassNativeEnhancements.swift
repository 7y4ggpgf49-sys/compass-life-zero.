import SwiftUI
import SwiftData
import UIKit

@MainActor
enum CompassNativeHaptics {
    static func success() {
        guard UserDefaults.standard.object(forKey: "compass.native.haptics") as? Bool ?? true else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func selection() {
        guard UserDefaults.standard.object(forKey: "compass.native.haptics") as? Bool ?? true else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

// Native command center: all calculations run against the local SwiftData store.
struct CompassCommandCenterView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \CompassEntry.updatedAt, order: .reverse) private var entries: [CompassEntry]
    @AppStorage("compass.native.favoriteModules") private var favoriteRaw = "planning,money,chat,studio"
    @AppStorage("compass.native.compactDashboard") private var compactDashboard = false
    @State private var search = ""
    @State private var selectedModule = "All"
    @State private var sortMode = "Recently updated"
    @State private var showingQuickAdd = false
    @State private var quickTitle = ""
    @State private var quickDetails = ""
    @State private var quickModule = "planning"
    @State private var status = ""

    private var favorites: Set<String> { Set(favoriteRaw.split(separator: ",").map(String.init)) }
    private var openTasks: [CompassEntry] { entries.filter { $0.moduleID == "planning" && !$0.isComplete && $0.category != "Goal" } }
    private var overdueTasks: [CompassEntry] {
        openTasks.filter { entry in
            let parts = entry.category.components(separatedBy: "|")
            guard parts.count > 1, let date = ISO8601DateFormatter().date(from: parts[1]) else { return false }
            return Calendar.current.startOfDay(for: date) < Calendar.current.startOfDay(for: .now)
        }
    }
    private var monthTransactions: [CompassEntry] {
        let start = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .distantPast
        return entries.filter { $0.moduleID == "money" && ($0.category == "Income" || $0.category == "Expense") && $0.createdAt >= start }
    }
    private var monthIncome: Double { monthTransactions.filter { $0.category == "Income" }.compactMap(\.amount).reduce(0, +) }
    private var monthExpenses: Double { monthTransactions.filter { $0.category == "Expense" }.compactMap(\.amount).reduce(0, +) }
    private var modules: [CompassModule] { CompassModuleCatalog.all }
    private var visibleEntries: [CompassEntry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        var rows = entries.filter { entry in
            (selectedModule == "All" || entry.moduleID == selectedModule) &&
            (query.isEmpty || entry.title.localizedCaseInsensitiveContains(query) ||
             entry.details.localizedCaseInsensitiveContains(query) ||
             entry.category.localizedCaseInsensitiveContains(query))
        }
        if sortMode == "Oldest first" { rows.sort { $0.updatedAt < $1.updatedAt } }
        else if sortMode == "Title" { rows.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending } }
        else { rows.sort { $0.updatedAt > $1.updatedAt } }
        return Array(rows.prefix(100))
    }

    var body: some View {
        List {
            Section {
                HStack {
                    metric("Open tasks", value: openTasks.count.formatted(), symbol: "checklist")
                    Spacer()
                    metric("Overdue", value: overdueTasks.count.formatted(), symbol: "exclamationmark.circle", warning: !overdueTasks.isEmpty)
                    Spacer()
                    metric("Saved", value: entries.count.formatted(), symbol: "externaldrive")
                }
                if !compactDashboard {
                    HStack {
                        metric("Income", value: monthIncome.formatted(.currency(code: currency)), symbol: "arrow.down.left")
                        Spacer()
                        metric("Expenses", value: monthExpenses.formatted(.currency(code: currency)), symbol: "arrow.up.right")
                        Spacer()
                        metric("Net", value: (monthIncome - monthExpenses).formatted(.currency(code: currency)), symbol: "equal")
                    }
                    Text("Money totals use records created this calendar month. All data is read from this iPhone.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: { Text("At a glance") }

            Section("Favorite workspaces") {
                let favoriteModules = modules.filter { favorites.contains($0.id) }
                if favoriteModules.isEmpty {
                    Text("No favorites. Use the star control in Workspace settings below.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(favoriteModules) { module in
                        NavigationLink(value: module) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(module.name)
                                    Text(module.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: module.symbol).foregroundStyle(.yellow)
                            }
                        }
                    }
                }
                NavigationLink { CompassFavoriteWorkspaceSettings(favoriteRaw: $favoriteRaw) } label: {
                    Label("Manage favorites", systemImage: "star")
                }
            }

            Section("More native tools") {
                NavigationLink { CompassDataAuditView() } label: { Label("Data audit and cleanup", systemImage: "checkmark.shield") }
                NavigationLink { CompassNativePreferencesView() } label: { Label("App preferences", systemImage: "slider.horizontal.3") }
                NavigationLink { CompassPlanningFocusView() } label: { Label("Planning focus and agenda", systemImage: "calendar.day.timeline.left") }
                NavigationLink { CompassMoneyReportView() } label: { Label("Money reports and CSV export", systemImage: "chart.bar.doc.horizontal") }
                NavigationLink { CompassDiagnosticsView() } label: { Label("App and data diagnostics", systemImage: "stethoscope") }
                NavigationLink { CompassDataQualityView() } label: { Label("Eight-point data quality scan", systemImage: "checkmark.seal") }
            }

            Section("Quick capture") {
                Button { showingQuickAdd = true } label: {
                    Label("Create a local record", systemImage: "plus.circle.fill")
                }
                NavigationLink { CompassReminderView() } label: {
                    Label("Schedule a reminder", systemImage: "bell.badge")
                }
                NavigationLink { CompassDataToolsView() } label: {
                    Label("Backup and migration", systemImage: "externaldrive")
                }
            }

            Section("Search all local records") {
                TextField("Search titles, notes and categories", text: $search)
                    .textInputAutocapitalization(.never)
                Picker("Workspace", selection: $selectedModule) {
                    Text("All").tag("All")
                    ForEach(modules) { module in Text(module.name).tag(module.id) }
                }
                Picker("Sort", selection: $sortMode) {
                    Text("Recently updated").tag("Recently updated")
                    Text("Oldest first").tag("Oldest first")
                    Text("Title").tag("Title")
                }
                .pickerStyle(.menu)
                Text("\(visibleEntries.count) matching records, showing up to 100")
                    .font(.caption).foregroundStyle(.secondary)
                if visibleEntries.isEmpty {
                    ContentUnavailableView("No matching records", systemImage: "magnifyingglass",
                        description: Text("Try another search or workspace filter."))
                } else {
                    ForEach(visibleEntries) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(entry.title).font(.headline)
                                Spacer()
                                Text(moduleName(entry.moduleID)).font(.caption).foregroundStyle(.secondary)
                            }
                            if !entry.details.isEmpty {
                                Text(entry.details).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            }
                            HStack {
                                Text(entry.category)
                                Spacer()
                                Text(entry.updatedAt.formatted(date: .abbreviated, time: .shortened))
                            }.font(.caption2).foregroundStyle(.tertiary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }

            Section("Local data health") {
                LabeledContent("Records", value: entries.count.formatted())
                LabeledContent("Workspaces with records", value: Set(entries.map(\.moduleID)).count.formatted())
                LabeledContent("Records missing a title", value: entries.filter { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count.formatted())
                LabeledContent("Records over 10,000 characters", value: entries.filter { $0.details.count > 10_000 }.count.formatted())
                Text("This is a local consistency check. It does not upload records or certify a complete backup.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Dashboard preferences") {
                Toggle("Compact dashboard", isOn: $compactDashboard)
                Text("Compact mode hides the income and expense summary.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !status.isEmpty {
                Section("Status") { Text(status).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Command Center")
        .sheet(isPresented: $showingQuickAdd) {
            NavigationStack {
                Form {
                    Section("New local record") {
                        TextField("Title", text: $quickTitle)
                        TextField("Details", text: $quickDetails, axis: .vertical).lineLimit(3...6)
                        Picker("Workspace", selection: $quickModule) {
                            ForEach(modules) { module in Text(module.name).tag(module.id) }
                        }
                    }
                }
                .navigationTitle("Quick capture")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingQuickAdd = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { saveQuickRecord() }
                            .disabled(quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private var currency: String { Locale.current.currency?.identifier ?? "USD" }
    private func metric(_ title: String, value: String, symbol: String, warning: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(warning ? .red : .primary)
        }
        .accessibilityElement(children: .combine)
    }
    private func moduleName(_ id: String) -> String { modules.first(where: { $0.id == id })?.name ?? id }
    private func saveQuickRecord() {
        let title = quickTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let details = String(quickDetails.prefix(10_000))
        guard !title.isEmpty, title.count <= 200 else {
            status = "Use a title between 1 and 200 characters."
            return
        }
        modelContext.insert(CompassEntry(moduleID: quickModule, title: title, details: details, category: "Quick capture"))
        do {
            try modelContext.save()
            status = "Quick capture saved locally."
        } catch {
            status = "Could not save the record. Try again."
        }
        showingQuickAdd = false
        quickTitle = ""
        quickDetails = ""
    }
}

private struct CompassFavoriteWorkspaceSettings: View {
    @Binding var favoriteRaw: String
    var body: some View {
        List {
            ForEach(CompassModuleCatalog.all) { module in
                Toggle(isOn: Binding(
                    get: { Set(favoriteRaw.split(separator: ",").map(String.init)).contains(module.id) },
                    set: { enabled in
                        var values = Set(favoriteRaw.split(separator: ",").map(String.init))
                        if enabled { values.insert(module.id) } else { values.remove(module.id) }
                        favoriteRaw = values.sorted().joined(separator: ",")
                    }
                )) {
                    Label(module.name, systemImage: module.symbol)
                }
            }
        }
        .navigationTitle("Favorite workspaces")
    }
}
