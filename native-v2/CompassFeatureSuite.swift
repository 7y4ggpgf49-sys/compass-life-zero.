import SwiftUI
import SwiftData
import LocalAuthentication
import Charts

struct CompassPlanningView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var title = ""
    @State private var detail = ""
    @State private var due = Date.now
    @State private var priority = "Normal"
    @State private var recurrence = "Never"
    @State private var dependencyID = ""
    @State private var goalTarget = "100"
    @State private var goalMode = false
    @State private var editingGoal: CompassEntry?
    @State private var milestoneTitle = ""
    @State private var milestoneDate = Date.now
    @State private var milestoneTaskID = ""
    @State private var searchText = ""
    @State private var statusFilter = "Open"
    @State private var editingTask: CompassEntry?

    private var tasks: [CompassEntry] {
        all.filter { $0.moduleID == "planning" && $0.category != "Goal" && !$0.category.hasPrefix("Milestone") }
            .sorted { taskDate($0) < taskDate($1) }
    }
    private var visibleTasks: [CompassEntry] {
        tasks.filter { entry in
            let matchesStatus = statusFilter == "All" ||
                (statusFilter == "Open" && !entry.isComplete) ||
                (statusFilter == "Done" && entry.isComplete)
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = query.isEmpty || entry.title.localizedCaseInsensitiveContains(query) ||
                entry.details.localizedCaseInsensitiveContains(query)
            return matchesStatus && matchesSearch
        }
    }
    private var goals: [CompassEntry] {
        all.filter { $0.moduleID == "planning" && $0.category == "Goal" }.sorted { $0.updatedAt > $1.updatedAt }
    }
    private var milestones: [CompassEntry] {
        all.filter { $0.moduleID == "planning" && $0.category.hasPrefix("Milestone") }
            .sorted { dateForMilestone($0) < dateForMilestone($1) }
    }
    private var done: Int { tasks.filter(\.isComplete).count }
    private var overdue: Int {
        tasks.filter { !$0.isComplete && Calendar.current.startOfDay(for: taskDate($0)) < Calendar.current.startOfDay(for: .now) }.count
    }
    private var completedThisWeek: Int {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .distantPast
        return tasks.filter { $0.isComplete && $0.updatedAt >= weekAgo }.count
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Label("Tasks", systemImage: "checklist")
                    Spacer()
                    Text("\(done) of \(tasks.count) complete").foregroundStyle(.secondary)
                }
                ProgressView(value: tasks.isEmpty ? 0 : Double(done) / Double(tasks.count))
                HStack {
                    Label("\(overdue) overdue", systemImage: "exclamationmark.circle")
                        .foregroundStyle(overdue > 0 ? .red : .secondary)
                    Spacer()
                    Label("\(completedThisWeek) completed in 7 days", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                }.font(.caption)
            }
            Section("Create") {
                Picker("Type", selection: $goalMode) {
                    Text("Task").tag(false)
                    Text("Goal").tag(true)
                }.pickerStyle(.segmented)
                TextField(goalMode ? "Goal title" : "Task title", text: $title)
                TextField("Notes or next action", text: $detail, axis: .vertical)
                if goalMode {
                    TextField("Goal target", text: $goalTarget).keyboardType(.decimalPad)
                }
                if !goalMode {
                    DatePicker("Due date", selection: $due, displayedComponents: .date)
                    Picker("Priority", selection: $priority) {
                        Text("Low").tag("Low")
                        Text("Normal").tag("Normal")
                        Text("High").tag("High")
                    }
                    Picker("Repeat", selection: $recurrence) {
                        ForEach(["Never", "Daily", "Weekly", "Monthly"], id: \.self) { Text($0) }
                    }
                    Picker("Blocked by", selection: $dependencyID) {
                        Text("No dependency").tag("")
                        ForEach(tasks.filter { !$0.isComplete }) { task in
                            Text(task.title).tag(task.id.uuidString)
                        }
                    }
                }
                Button("Save \(goalMode ? "goal" : "task")") { add() }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              (goalMode && (parsedGoalTarget == nil || (parsedGoalTarget ?? 0) <= 0)))
            }
            Section("Milestones") {
                TextField("Milestone name", text: $milestoneTitle)
                DatePicker("Target date", selection: $milestoneDate, displayedComponents: .date)
                Picker("Verification task", selection: $milestoneTaskID) {
                    Text("Manual verification").tag("")
                    ForEach(tasks) { task in Text(task.title).tag(task.id.uuidString) }
                }
                Text("When a task is selected, the milestone stays unverified until that task is complete.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Add milestone") { addMilestone() }
                    .disabled(milestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if milestones.isEmpty {
                    Text("No milestones yet. Add important dates and track completion.")
                        .foregroundStyle(.secondary)
                }
                ForEach(milestones) { item in
                    HStack {
                        Button {
                            guard canVerifyMilestone(item) else { return }
                            item.isComplete.toggle()
                            item.updatedAt = .now
                            CompassNativeHaptics.selection()
                        } label: {
                            Image(systemName: item.isComplete ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(item.isComplete ? .green : (canVerifyMilestone(item) ? .secondary : .orange))
                        }
                        .buttonStyle(.plain)
                        .disabled(!item.isComplete && !canVerifyMilestone(item))
                        .accessibilityHint(milestoneRequirement(item))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.title).strikethrough(item.isComplete)
                            Text(dateForMilestone(item).formatted(date: .abbreviated, time: .omitted))
                                .font(.caption).foregroundStyle(.secondary)
                            Text(milestoneRequirement(item))
                                .font(.caption).foregroundStyle(item.isComplete ? .green : .secondary)
                            Text(CompassPlanningEngine.milestoneState(
                                target: dateForMilestone(item), completed: item.isComplete
                            ))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(item.isComplete ? .green :
                                (CompassPlanningEngine.milestoneState(target: dateForMilestone(item), completed: false) == "Overdue" ? .red : .secondary))
                        }
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { try? CompassDeletionService.delete([item], from: context) }
                    }
                }
            }
            Section("Goals") {
                if goals.isEmpty { Text("No goals yet. Add one above.").foregroundStyle(.secondary) }
                ForEach(goals) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title).font(.headline)
                        if let target = entry.amount, target > 0 {
                            let progress = goalProgress(entry)
                            ProgressView(value: min(1, max(0, progress / target)))
                            Text("\(progress.formatted()) of \(target.formatted())")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if !goalNotes(entry).isEmpty { Text(goalNotes(entry)).font(.caption).foregroundStyle(.secondary) }
                        Button("Update progress") { editingGoal = entry }
                            .font(.caption)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { try? CompassDeletionService.delete([entry], from: context) } }
                }
            }
            Section("Task list") {
                TextField("Search tasks", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("Show", selection: $statusFilter) {
                    ForEach(["Open", "Done", "All"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                if visibleTasks.isEmpty {
                    ContentUnavailableView("No matching tasks", systemImage: "checklist",
                        description: Text("Change the filter or add a task above."))
                }
                ForEach(visibleTasks) { entry in
                    HStack(alignment: .top, spacing: 10) {
                        Button { toggle(entry) } label: {
                            Image(systemName: entry.isComplete ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(entry.isComplete ? .green : .secondary)
                                .font(.title2)
                        }
                        .buttonStyle(.plain)
                        .disabled(isBlocked(entry))
                        .accessibilityHint(isBlocked(entry) ? "Complete the prerequisite task first." : "Toggle task completion.")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.title).strikethrough(entry.isComplete)
                            HStack(spacing: 8) {
                                Text(taskDate(entry).formatted(date: .abbreviated, time: .omitted))
                                Text(taskPriority(entry))
                                if taskRecurrence(entry) != "Never" { Text("Repeats \(taskRecurrence(entry).lowercased())") }
                            }.font(.caption).foregroundStyle(.secondary)
                            if let prerequisite = dependencyTask(entry) {
                                Label("Blocked by: \(prerequisite.title)", systemImage: "link")
                                    .font(.caption).foregroundStyle(.orange)
                            }
                            if !entry.details.isEmpty { Text(entry.details).font(.caption).foregroundStyle(.secondary) }
                            if !entry.isComplete && Calendar.current.startOfDay(for: taskDate(entry)) < Calendar.current.startOfDay(for: .now) {
                                Text("Overdue").font(.caption.weight(.semibold)).foregroundStyle(.red)
                            }
                        }
                        Spacer(minLength: 0)
                        Button { editingTask = entry } label: {
                            Image(systemName: "pencil").foregroundStyle(.secondary)
                        }.buttonStyle(.plain).accessibilityLabel("Edit task")
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { try? CompassDeletionService.delete([entry], from: context) }
                    }
                }
            }
        }
        .navigationTitle("Planning")
        .onAppear { recoverMissedRecurringTasks() }
        .sheet(item: $editingTask) { task in
            NavigationStack {
                CompassTaskEditor(entry: task, availableTasks: tasks)
            }
        }
        .sheet(item: $editingGoal) { goal in
            NavigationStack {
                CompassGoalProgressEditor(entry: goal)
            }
        }
    }

    private func recoverMissedRecurringTasks() {
        do {
            let records = try context.fetch(FetchDescriptor<CompassEntry>())
                .filter { $0.moduleID == "planning" && $0.category.hasPrefix("Task|") }
            var known = Set(records.map {
                recurringSignature(title: $0.title, date: taskDate($0), recurrence: taskRecurrence($0),
                                   priority: taskPriority($0), dependency: dependencyIdentifier(for: $0))
            })
            let calendar = Calendar.current
            let startOfToday = calendar.startOfDay(for: .now)
            let cutoff = calendar.date(byAdding: .day, value: 1, to: startOfToday)?.addingTimeInterval(-1) ?? .now
            var generated = 0
            for task in records where taskRecurrence(task) != "Never" && generated < 500 {
                let recurrence = taskRecurrence(task)
                let dependency = dependencyIdentifier(for: task)
                let dates = CompassPlanningEngine.recoverOccurrences(
                    due: taskDate(task), frequency: recurrence, through: cutoff,
                    maximum: min(100, 500 - generated), calendar: calendar
                )
                for candidate in dates {
                    let key = recurringSignature(title: task.title, date: candidate, recurrence: recurrence,
                                                 priority: taskPriority(task), dependency: dependency)
                    guard known.insert(key).inserted else { continue }
                    let candidateDate = ISO8601DateFormatter().string(from: candidate)
                    let candidatePriority = taskPriority(task)
                    let category = "Task|\(candidateDate)|\(recurrence)|\(candidatePriority)|\(dependency ?? "")"
                    context.insert(CompassEntry(moduleID: "planning", title: task.title,
                                                 details: task.details, category: category))
                    generated += 1
                    if generated >= 500 { break }
                }
            }
            if generated > 0 {
                try context.save()
                CompassNativeHaptics.success()
            }
        } catch {
            // Preserve existing tasks if recovery cannot be saved.
        }
    }

    private func recurringSignature(title: String, date: Date, recurrence: String, priority: String, dependency: String?) -> String {
        let day = Calendar.current.startOfDay(for: date).timeIntervalSince1970
        return [title, String(Int(day)), recurrence, priority, dependency ?? ""].joined(separator: "|")
    }

    private func dateForMilestone(_ entry: CompassEntry) -> Date {
        ISO8601DateFormatter().date(from: entry.details) ?? entry.createdAt
    }
    private func verificationTask(_ milestone: CompassEntry) -> CompassEntry? {
        let parts = milestone.category.components(separatedBy: "|")
        guard parts.count > 1, let id = UUID(uuidString: parts[1]) else { return nil }
        return tasks.first { $0.id == id }
    }
    private func canVerifyMilestone(_ milestone: CompassEntry) -> Bool {
        guard milestone.category.contains("|") else {
            return CompassPlanningEngine.canVerifyMilestone(isComplete: milestone.isComplete, requiredTaskComplete: nil)
        }
        return CompassPlanningEngine.canVerifyMilestone(
            isComplete: milestone.isComplete,
            requiredTaskComplete: verificationTask(milestone)?.isComplete ?? false
        )
    }
    private func milestoneRequirement(_ milestone: CompassEntry) -> String {
        guard milestone.category.contains("|") else { return "Manual verification" }
        guard let requiredTask = verificationTask(milestone) else { return "Verification task unavailable" }
        return requiredTask.isComplete ? "Required task complete: \(requiredTask.title)" : "Awaiting task: \(requiredTask.title)"
    }
    private func addMilestone() {
        let clean = milestoneTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 160 else { return }
        context.insert(CompassEntry(moduleID: "planning", title: clean,
                                    details: ISO8601DateFormatter().string(from: milestoneDate),
                                    category: milestoneTaskID.isEmpty ? "Milestone" : "Milestone|\(milestoneTaskID)"))
        CompassNativeHaptics.success()
        milestoneTitle = ""
        milestoneDate = .now
        milestoneTaskID = ""
    }
    private var parsedGoalTarget: Double? {
        Double(goalTarget.replacingOccurrences(of: ",", with: ""))
    }
    private func goalProgress(_ entry: CompassEntry) -> Double {
        for line in entry.details.components(separatedBy: .newlines) where line.hasPrefix("Progress: ") {
            if let value = Double(line.replacingOccurrences(of: "Progress: ", with: "")), value.isFinite {
                return max(0, value)
            }
        }
        return 0
    }
    private func goalNotes(_ entry: CompassEntry) -> String {
        entry.details.components(separatedBy: .newlines)
            .filter { !$0.hasPrefix("Progress: ") && !$0.hasPrefix("Deadline: ") }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private func taskDate(_ entry: CompassEntry) -> Date {
        let parts = entry.category.components(separatedBy: "|")
        guard parts.count >= 2, let date = ISO8601DateFormatter().date(from: parts[1]) else { return entry.createdAt }
        return date
    }
    private func taskRecurrence(_ entry: CompassEntry) -> String {
        let parts = entry.category.components(separatedBy: "|")
        return parts.count >= 3 ? parts[2] : "Never"
    }
    private func taskPriority(_ entry: CompassEntry) -> String {
        let parts = entry.category.components(separatedBy: "|")
        return parts.count >= 4 ? parts[3] : "Normal"
    }
    private func dependencyIdentifier(for entry: CompassEntry) -> String? {
        let parts = entry.category.components(separatedBy: "|")
        return parts.count >= 5 && !parts[4].isEmpty ? parts[4] : nil
    }
    private func dependencyTask(_ entry: CompassEntry) -> CompassEntry? {
        guard let id = dependencyIdentifier(for: entry), let uuid = UUID(uuidString: id) else { return nil }
        return tasks.first { $0.id == uuid && !$0.isComplete }
    }
    private func isBlocked(_ entry: CompassEntry) -> Bool {
        !entry.isComplete && dependencyTask(entry) != nil
    }
    private func toggle(_ entry: CompassEntry) {
        guard !isBlocked(entry) else { return }
        entry.isComplete.toggle()
        entry.updatedAt = .now
        CompassNativeHaptics.selection()
        if entry.isComplete {
            let recurrence = taskRecurrence(entry)
            if recurrence != "Never",
               let next = CompassPlanningEngine.nextOccurrence(after: taskDate(entry), frequency: recurrence) {
                let nextDay = Calendar.current.startOfDay(for: next)
                let alreadyExists = tasks.contains {
                    $0.title == entry.title &&
                    Calendar.current.isDate(taskDate($0), inSameDayAs: nextDay) &&
                    taskRecurrence($0) == recurrence
                }
                if !alreadyExists {
                    let category = "Task|\(ISO8601DateFormatter().string(from: next))|\(recurrence)|\(taskPriority(entry))|\(dependencyIdentifier(for: entry) ?? "")"
                    context.insert(CompassEntry(moduleID: "planning", title: entry.title, details: entry.details, category: category))
                }
            }
        }
    }
    private func add() {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let category = goalMode ? "Goal" : "Task|\(ISO8601DateFormatter().string(from: due))|\(recurrence)|\(priority)|\(dependencyID)"
        context.insert(CompassEntry(moduleID: "planning", title: clean, details: detail, category: category,
                                    amount: goalMode ? parsedGoalTarget : nil))
        CompassNativeHaptics.success()
        title = ""; detail = ""; goalTarget = "100"; goalMode = false; recurrence = "Never"; priority = "Normal"; dependencyID = ""; due = .now
    }
}

private struct CompassGoalProgressEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var entry: CompassEntry
    @State private var progress = ""

    var body: some View {
        Form {
            Section("Goal progress") {
                LabeledContent("Target", value: (entry.amount ?? 0).formatted())
                TextField("Current progress", text: $progress).keyboardType(.decimalPad)
                if let value = Double(progress), value.isFinite, value >= 0, let target = entry.amount, target > 0 {
                    ProgressView(value: min(1, value / target))
                    Text("\(value.formatted()) of \(target.formatted())")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Update goal")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    guard let value = Double(progress), value.isFinite, value >= 0, value < 1_000_000_000 else { return }
                    let notes = entry.details.components(separatedBy: .newlines)
                        .filter { !$0.hasPrefix("Progress: ") }
                    entry.details = (["Progress: \(value)"] + notes).joined(separator: "\n")
                    entry.updatedAt = .now
                    dismiss()
                }
                .disabled(Double(progress) == nil || !(Double(progress)?.isFinite ?? false) || (Double(progress) ?? -1) < 0)
            }
        }
        .onAppear {
            let line = entry.details.components(separatedBy: .newlines).first { $0.hasPrefix("Progress: ") }
            progress = line?.replacingOccurrences(of: "Progress: ", with: "") ?? "0"
        }
    }
}

private struct CompassTaskEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var entry: CompassEntry
    let availableTasks: [CompassEntry]
    @State private var title = ""
    @State private var details = ""
    @State private var due = Date.now
    @State private var priority = "Normal"
    @State private var recurrence = "Never"
    @State private var dependencyID = ""

    private func createsDependencyCycle(using candidate: CompassEntry) -> Bool {
        var visited = Set<UUID>()
        var current: CompassEntry? = candidate
        while let node = current, visited.insert(node.id).inserted {
            if node.id == entry.id { return true }
            let parts = node.category.components(separatedBy: "|")
            guard parts.count >= 5, let id = UUID(uuidString: parts[4]) else { return false }
            current = availableTasks.first { $0.id == id }
        }
        return current != nil
    }

    var body: some View {
        Form {
            Section("Task") {
                TextField("Title", text: $title)
                TextField("Notes", text: $details, axis: .vertical).lineLimit(3...6)
                DatePicker("Due date", selection: $due, displayedComponents: .date)
                Picker("Priority", selection: $priority) {
                    ForEach(["Low", "Normal", "High"], id: \.self) { Text($0) }
                }
                Picker("Repeat", selection: $recurrence) {
                    ForEach(["Never", "Daily", "Weekly", "Monthly"], id: \.self) { Text($0) }
                }
                Picker("Blocked by", selection: $dependencyID) {
                    Text("No dependency").tag("")
                    ForEach(availableTasks.filter { $0.id != entry.id && !createsDependencyCycle(using: $0) }) { task in
                        Text(task.title).tag(task.id.uuidString)
                    }
                }
            }
        }
        .navigationTitle("Edit task")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    entry.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    entry.details = details
                    entry.category = "Task|\(ISO8601DateFormatter().string(from: due))|\(recurrence)|\(priority)|\(dependencyID)"
                    entry.updatedAt = .now
                    dismiss()
                }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .onAppear {
            title = entry.title
            details = entry.details
            let parts = entry.category.components(separatedBy: "|")
            if parts.count >= 2, let date = ISO8601DateFormatter().date(from: parts[1]) { due = date }
            if parts.count >= 3, ["Never", "Daily", "Weekly", "Monthly"].contains(parts[2]) { recurrence = parts[2] }
            if parts.count >= 4, ["Low", "Normal", "High"].contains(parts[3]) { priority = parts[3] }
            if parts.count >= 5 { dependencyID = parts[4] }
        }
    }
}

struct CompassMoneyView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var title = ""
    @State private var amount = ""
    @State private var category = "General"
    @State private var isIncome = false
    @State private var budgetCategory = ""
    @State private var budgetAmount = ""
    @State private var transactionSearch = ""
    @State private var transactionFilter = "All"
    @State private var periodMode = "All time"

    private var records: [CompassEntry] { all.filter { $0.moduleID == "money" }.sorted { $0.updatedAt > $1.updatedAt } }
    private var transactions: [CompassEntry] { records.filter { $0.category == "Income" || $0.category == "Expense" } }
    private var bills: [CompassEntry] { records.filter { $0.category == "Bill" } }
    private var budgets: [CompassEntry] { records.filter { $0.category == "Budget" } }
    private var currentMonthTransactions: [CompassEntry] {
        guard let interval = Calendar.current.dateInterval(of: .month, for: .now) else { return [] }
        return transactions.filter { $0.createdAt >= interval.start && $0.createdAt < interval.end }
    }
    private var currentMonthElapsedDays: Double {
        guard let interval = Calendar.current.dateInterval(of: .month, for: .now) else { return 1 }
        let elapsed = Calendar.current.dateComponents([.day], from: interval.start, to: .now).day ?? 0
        return Double(max(1, elapsed + 1))
    }
    private var currentMonthTotalDays: Double {
        guard let interval = Calendar.current.dateInterval(of: .month, for: .now) else { return 30 }
        return Double(Calendar.current.dateComponents([.day], from: interval.start, to: interval.end).day ?? 30)
    }
    private var periodTransactions: [CompassEntry] {
        guard periodMode == "This month",
              let start = Calendar.current.dateInterval(of: .month, for: .now)?.start else { return transactions }
        return transactions.filter { $0.createdAt >= start }
    }
    private var income: Double { periodTransactions.filter { $0.category == "Income" }.compactMap(\.amount).reduce(0,+) }
    private var expenses: Double { periodTransactions.filter { $0.category == "Expense" }.compactMap(\.amount).reduce(0,+) }
    private var visibleTransactions: [CompassEntry] {
        let query = transactionSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return periodTransactions.filter { row in
            let typeMatches = transactionFilter == "All" || row.category == transactionFilter
            let textMatches = query.isEmpty || row.title.localizedCaseInsensitiveContains(query) ||
                row.details.localizedCaseInsensitiveContains(query)
            return typeMatches && textMatches
        }
    }
    private var averageExpense: Double {
        let rows = periodTransactions.filter { $0.category == "Expense" }
        guard !rows.isEmpty else { return 0 }
        return rows.compactMap(\.amount).reduce(0,+) / Double(rows.count)
    }
    private var largestExpense: Double {
        periodTransactions.filter { $0.category == "Expense" }.compactMap(\.amount).max() ?? 0
    }
    private var currency: String { Locale.current.currency?.identifier ?? "USD" }
    private var categoryTotals: [(category: String, total: Double)] {
        let expenseRows = transactions.filter { $0.category == "Expense" }
        let grouped = Dictionary(grouping: expenseRows) { row in
            row.details.replacingOccurrences(of: "Category: ", with: "")
        }
        return grouped.map { key, rows in
            (category: key, total: rows.compactMap(\.amount).reduce(0, +))
        }.sorted { $0.total > $1.total }
    }
    private var monthTotals: [(month: Date, income: Double, expenses: Double)] {
        let months = (0..<6).compactMap { offset in
            Calendar.current.date(byAdding: .month, value: -offset, to: Calendar.current.startOfMonth(for: .now))
        }.reversed()
        return months.map { month in
            let next = Calendar.current.date(byAdding: .month, value: 1, to: month) ?? month
            let rows = transactions.filter { $0.createdAt >= month && $0.createdAt < next }
            let monthIncome = rows.filter { $0.category == "Income" }.compactMap(\.amount).reduce(0, +)
            let monthExpenses = rows.filter { $0.category == "Expense" }.compactMap(\.amount).reduce(0, +)
            return (month: month, income: monthIncome, expenses: monthExpenses)
        }
    }

    var body: some View {
        List {
            Section("Overview") {
                Picker("Period", selection: $periodMode) {
                    Text("All time").tag("All time")
                    Text("This month").tag("This month")
                }.pickerStyle(.segmented)
                LabeledContent("Income", value: income.formatted(.currency(code: currency)))
                LabeledContent("Expenses", value: expenses.formatted(.currency(code: currency)))
                LabeledContent("Net", value: (income-expenses).formatted(.currency(code: currency)))
                LabeledContent("Transactions", value: String(periodTransactions.count))
                LabeledContent("Average expense", value: averageExpense.formatted(.currency(code: currency)))
                LabeledContent("Largest expense", value: largestExpense.formatted(.currency(code: currency)))
            }
            Section("Bank connections") {
                NavigationLink { CompassBankConnectionSetupView() } label: {
                    Label("Connect Chime or another bank", systemImage: "building.columns")
                }
                Text("Bank authorization uses Plaid Link. Backend access credentials are stored in the iPhone Keychain.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Reports and reconciliation") {
                NavigationLink {
                    CompassMoneyReportView()
                } label: {
                    Label("Open financial report", systemImage: "chart.bar.doc.horizontal")
                }
                NavigationLink {
                    CompassMoneyImportView()
                } label: {
                    Label("Import transactions from CSV", systemImage: "doc.badge.arrow.up")
                }
                NavigationLink {
                    CompassMoneyReconciliationView()
                } label: {
                    Label("Review possible duplicate transactions", systemImage: "arrow.left.arrow.right")
                }
                Text("Import a Compass CSV export. Exact duplicate candidates are grouped for manual review. Bank connections and automatic account sync require a supported financial-data provider and separate credentials.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Add transaction") {
                TextField("Description", text: $title)
                TextField("Amount", text: $amount).keyboardType(.decimalPad)
                TextField("Category", text: $category)
                Picker("Type", selection: $isIncome) {
                    Text("Expense").tag(false)
                    Text("Income").tag(true)
                }.pickerStyle(.segmented)
                Button("Save transaction") { addTransaction() }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedAmount == nil || (parsedAmount ?? 0) <= 0)
            }

            Section("Spending by category") {
                if categoryTotals.isEmpty {
                    Text("Add expenses to see category totals.")
                        .foregroundStyle(.secondary)
                } else {
                    Chart(categoryTotals, id: \.category) { item in
                        BarMark(
                            x: .value("Spent", item.total),
                            y: .value("Category", item.category)
                        )
                    }
                    .frame(height: CGFloat(max(130, categoryTotals.count * 34)))
                    ForEach(categoryTotals, id: \.category) { item in
                        LabeledContent(item.category, value: item.total.formatted(.currency(code: currency)))
                    }
                }
            }
            Section("Six-month cash flow") {
                Chart {
                    ForEach(monthTotals, id: \.month) { item in
                        BarMark(x: .value("Month", item.month, unit: .month), y: .value("Income", item.income))
                            .foregroundStyle(.green.gradient)
                            .position(by: .value("Type", "Income"))
                        BarMark(x: .value("Month", item.month, unit: .month), y: .value("Expenses", item.expenses))
                            .foregroundStyle(.orange.gradient)
                            .position(by: .value("Type", "Expenses"))
                    }
                }
                .frame(height: 190)
                .chartLegend(position: .bottom)
                Text("Based on transaction dates saved on this iPhone. Imported entries retain their original dates.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Monthly budget targets") {
                TextField("Budget category", text: $budgetCategory)
                TextField("Target amount", text: $budgetAmount).keyboardType(.decimalPad)
                Button("Save budget target") { addBudget() }
                    .disabled(budgetCategory.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedBudget == nil || (parsedBudget ?? 0) <= 0)
                ForEach(budgets) { budget in
                    let spent = currentMonthTransactions.filter { $0.category == "Expense" && $0.details == "Category: \(budget.title)" }.compactMap(\.amount).reduce(0,+)
                    let target = budget.amount ?? 0
                    let remaining = target - spent
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(budget.title).font(.headline)
                            Spacer()
                            Text((budget.amount ?? 0).formatted(.currency(code: currency)))
                        }
                        ProgressView(value: target <= 0 ? 0 : min(1, spent / target))
                        Text("Spent this month: \(spent.formatted(.currency(code: currency)))").font(.caption).foregroundStyle(.secondary)
                        let forecast = spent / currentMonthElapsedDays * currentMonthTotalDays
                        Text("Month-end pace: \(forecast.formatted(.currency(code: currency)))")
                            .font(.caption).foregroundStyle(forecast > target ? .orange : .secondary)
                        Text(remaining >= 0 ? "\(remaining.formatted(.currency(code: currency))) remaining" : "\((-remaining).formatted(.currency(code: currency))) over budget")
                            .font(.caption).foregroundStyle(remaining >= 0 ? .secondary : .red)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { try? CompassDeletionService.delete([budget], from: context) } }
                }
            }
            Section("Bills") {
                ForEach(bills) { bill in
                    HStack {
                        Button {
                            bill.isComplete.toggle()
                            bill.updatedAt = .now
                        } label: {
                            Image(systemName: bill.isComplete ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(bill.isComplete ? .green : .secondary)
                        }.buttonStyle(.plain)
                        VStack(alignment: .leading) {
                            Text(bill.title)
                            Text(bill.details).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text((bill.amount ?? 0).formatted(.currency(code: currency)))
                    }
                    .swipeActions { Button("Delete", role: .destructive) { try? CompassDeletionService.delete([bill], from: context) } }
                }
            }
            Section("Transactions") {
                TextField("Search transactions", text: $transactionSearch)
                    .textInputAutocapitalization(.never)
                Picker("Type", selection: $transactionFilter) {
                    Text("All").tag("All")
                    Text("Income").tag("Income")
                    Text("Expenses").tag("Expense")
                }.pickerStyle(.segmented)
                Text("\(visibleTransactions.count) matching transactions")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(visibleTransactions) { row in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(row.title)
                            Text(row.details).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text((row.amount ?? 0).formatted(.currency(code: currency)))
                            .foregroundStyle(row.category == "Income" ? .green : .primary)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { try? CompassDeletionService.delete([row], from: context) } }
                }
            }
            Section {
                Text("Local ledger only. No bank connection, account access, payment or transaction is performed. Budget targets carry forward each calendar month. Spending and the month-end pace estimate use transactions dated in the current month.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Money")
    }

    private var parsedAmount: Double? { Double(amount.replacingOccurrences(of: ",", with: "")) }
    private var parsedBudget: Double? { Double(budgetAmount.replacingOccurrences(of: ",", with: "")) }
    private func addTransaction() {
        guard let value = parsedAmount, value.isFinite, value > 0, value < 1_000_000_000 else { return }
        let cat = isIncome ? "Income" : "Expense"
        let detail = isIncome ? "Source: \(category)" : "Category: \(category)"
        context.insert(CompassEntry(moduleID: "money", title: title, details: detail, category: cat, amount: value))
        CompassNativeHaptics.success()
        title = ""; amount = ""
    }
    private func addBudget() {
        guard let value = parsedBudget, value.isFinite, value > 0, value < 1_000_000_000 else { return }
        context.insert(CompassEntry(moduleID: "money", title: budgetCategory, details: "Budget target", category: "Budget", amount: value))
        CompassNativeHaptics.success()
        budgetCategory = ""; budgetAmount = ""
    }
}

struct CompassLocalChatView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var message = ""
    private var messages: [CompassEntry] { all.filter { $0.moduleID == "chat" }.sorted { $0.createdAt < $1.createdAt } }
    var body: some View {
        VStack(spacing: 0) {
            List {
                if messages.isEmpty {
                    ContentUnavailableView("No local conversation yet", systemImage: "bubble.left.and.bubble.right",
                                           description: Text("Save notes and conversation snippets here. AI responses are not simulated."))
                }
                ForEach(messages) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.title).font(.headline)
                        Text(item.details).textSelection(.enabled)
                        Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2).foregroundStyle(.tertiary)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { try? CompassDeletionService.delete([item], from: context) } }
                }
            }
            HStack(alignment: .bottom) {
                TextField("Save a message or note…", text: $message, axis: .vertical).lineLimit(1...5)
                    .textFieldStyle(.roundedBorder)
                Button("Save") { save() }.disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding()
        }
        .navigationTitle("Local Chat")
    }
    private func save() {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        context.insert(CompassEntry(moduleID: "chat", title: "You", details: text, category: "Local note"))
        message = ""
    }
}

struct CompassResearchView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var title = ""
    @State private var url = ""
    @State private var notes = ""
    @State private var status = "Sources stay local unless you explicitly fetch a public HTTPS page."
    @State private var fetching = false
    @State private var comparisonLeft = ""
    @State private var comparisonRight = ""

    private var sources: [CompassEntry] {
        all.filter { $0.moduleID == "research" }.sorted { $0.updatedAt > $1.updatedAt }
    }
    private var selectedLeft: CompassEntry? { sources.first { $0.id.uuidString == comparisonLeft } }
    private var selectedRight: CompassEntry? { sources.first { $0.id.uuidString == comparisonRight } }
    private var researchReport: String {
        let citations = sources.map { citation(for: $0) }
        let evidence = sources.map { source in
            "## \(source.title)\n\(source.details)"
        }
        return (["COMPASS RESEARCH REPORT", "Generated: \(Date.now.formatted(date: .long, time: .shortened))",
                 "Sources: \(sources.count)", "", "CITATIONS"] + citations + ["", "SOURCE NOTES"] + evidence)
            .joined(separator: "\n\n")
    }

    var body: some View {
        List {
            Section("Capture a source") {
                TextField("Source title", text: $title)
                TextField("Public HTTPS URL", text: $url)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                TextField("Your evidence notes", text: $notes, axis: .vertical).lineLimit(2...5)
                Button {
                    Task { await fetchSource() }
                } label: {
                    if fetching {
                        Label("Fetching page…", systemImage: "hourglass")
                    } else {
                        Label("Fetch public page details", systemImage: "arrow.down.doc")
                    }
                }
                .disabled(fetching || url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Save notes without fetching") { saveManual() }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
            Section("Research library") {
                if sources.isEmpty {
                    ContentUnavailableView("No saved sources", systemImage: "books.vertical",
                                           description: Text("Save a citation or fetch a public page to begin your research library."))
                }
                ForEach(sources) { source in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(source.title).font(.headline)
                        if !source.details.isEmpty {
                            Text(source.details).font(.subheadline).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                        Text(source.category).font(.caption).foregroundStyle(.tertiary)
                    }
                    .swipeActions { Button("Delete", role: .destructive) { try? CompassDeletionService.delete([source], from: context) } }
                }
            }
            Section("Compare evidence") {
                Picker("First source", selection: $comparisonLeft) {
                    Text("Choose source").tag("")
                    ForEach(sources) { source in Text(source.title).tag(source.id.uuidString) }
                }
                Picker("Second source", selection: $comparisonRight) {
                    Text("Choose source").tag("")
                    ForEach(sources) { source in Text(source.title).tag(source.id.uuidString) }
                }
                if let left = selectedLeft, let right = selectedRight {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(left.title).font(.headline)
                        Text(evidenceExcerpt(left)).font(.subheadline)
                        Divider()
                        Text(right.title).font(.headline)
                        Text(evidenceExcerpt(right)).font(.subheadline)
                        Text("Compare the claims and source dates yourself. Compass does not determine whether either source is true.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ShareLink(item: comparisonText(left, right)) {
                        Label("Share evidence comparison", systemImage: "square.and.arrow.up")
                    }
                }
            }
            Section("Citation and report") {
                if sources.isEmpty {
                    Text("Save sources to build citations and a research report.")
                        .foregroundStyle(.secondary)
                } else {
                    ShareLink(item: researchReport) {
                        Label("Export research report", systemImage: "doc.text")
                    }
                    ForEach(sources) { source in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(citation(for: source)).font(.footnote)
                            Label(sourceHasPublicHTTPSURL(source) ? "HTTPS URL recorded" : "Manual source details",
                                  systemImage: sourceHasPublicHTTPSURL(source) ? "checkmark.seal" : "info.circle")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section("Research limits") {
                Text("Fetch accepts public HTTPS web pages only. Citation formatting uses locally saved title, URL and capture date. A valid HTTPS address does not verify authorship, accuracy or source trustworthiness. Compare evidence against original publications. Some sites block automated requests or render content with JavaScript.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Research")
    }

    private func sourceURL(_ source: CompassEntry) -> URL? {
        guard let line = source.details.components(separatedBy: .newlines).first(where: { $0.hasPrefix("URL: ") }),
              let url = URL(string: String(line.dropFirst(5))),
              url.scheme?.lowercased() == "https", url.host != nil else { return nil }
        return url
    }

    private func sourceHasPublicHTTPSURL(_ source: CompassEntry) -> Bool {
        sourceURL(source) != nil
    }

    private func citation(for source: CompassEntry) -> String {
        let date = source.createdAt.formatted(date: .long, time: .omitted)
        let url = sourceURL(source)?.absoluteString ?? "URL not recorded"
        return "\(source.title). (Retrieved \(date)). \(url)"
    }

    private func evidenceExcerpt(_ source: CompassEntry) -> String {
        let marker = "Page text: "
        guard let range = source.details.range(of: marker) else {
            return String(source.details.prefix(700))
        }
        return String(source.details[range.upperBound...].prefix(700))
    }

    private func comparisonText(_ left: CompassEntry, _ right: CompassEntry) -> String {
        "COMPASS EVIDENCE COMPARISON\n\nSOURCE A\n\(citation(for: left))\n\(evidenceExcerpt(left))\n\nSOURCE B\n\(citation(for: right))\n\(evidenceExcerpt(right))\n\nThis comparison organizes saved evidence. It does not determine factual accuracy."
    }

    @MainActor
    private func fetchSource() async {
        guard !fetching else { return }
        fetching = true
        defer { fetching = false }
        do {
            let page = try await CompassResearchFetcher.fetch(url)
            let sourceTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? page.title : title.trimmingCharacters(in: .whitespacesAndNewlines)
            let details = [
                "URL: \(page.url.absoluteString)",
                page.description.isEmpty ? "" : "Description: \(page.description)",
                page.excerpt.isEmpty ? "" : "Page text: \(page.excerpt)",
                notes.isEmpty ? "" : "Research notes: \(notes)"
            ].filter { !$0.isEmpty }.joined(separator: "\n\n")
            context.insert(CompassEntry(moduleID: "research", title: sourceTitle, details: details, category: "Fetched snapshot"))
            title = ""
            url = ""
            notes = ""
            status = "Page details saved locally. Verify claims against the original source."
        } catch {
            status = "Fetch failed. Check the public HTTPS address, connection and site access rules."
        }
    }

    private func saveManual() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let details = [url, notes].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
        context.insert(CompassEntry(moduleID: "research", title: cleanTitle, details: details, category: "Saved citation"))
        title = ""
        url = ""
        notes = ""
        status = "Citation saved locally."
    }
}
struct CompassAgentsView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var mission = ""
    @State private var objective = ""

    private var missions: [CompassEntry] {
        all.filter { $0.moduleID == "agents" && $0.category != "History" }.sorted { $0.updatedAt > $1.updatedAt }
    }
    private var approvalQueue: [CompassEntry] { missions.filter { $0.category == "Awaiting approval" } }
    private var missionHistory: [CompassEntry] {
        all.filter { $0.moduleID == "agents" && $0.category == "History" }.sorted { $0.createdAt > $1.createdAt }
    }

    private var cleanMission: String {
        mission.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var cleanSteps: [String] {
        var seen = Set<String>()
        return objective.split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.count <= 240 && seen.insert($0.lowercased()).inserted }
            .prefix(30).map { $0 }
    }

    var body: some View {
        List {
            Section("New mission") {
                TextField("Mission name (100 characters max)", text: $mission)
                TextField("One action per line, 30 steps max", text: $objective, axis: .vertical).lineLimit(4...9)
                Text("\(cleanSteps.count) unique valid steps. Each step is limited to 240 characters.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Create mission checklist") { createMission() }
                    .disabled(cleanMission.isEmpty || cleanMission.count > 100 || cleanSteps.isEmpty)
            }
            Section("Approval queue") {
                if approvalQueue.isEmpty {
                    Text("No missions awaiting approval.").foregroundStyle(.secondary)
                }
                ForEach(approvalQueue) { item in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item.title).font(.headline)
                            Text("\(item.details.components(separatedBy: .newlines).count) planned steps")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Approve and start") {
                            item.category = "In progress"
                            item.updatedAt = .now
                            recordMissionAction(item, action: "Approved and started")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            Section("Mission board") {
                if missions.isEmpty {
                    ContentUnavailableView("No missions", systemImage: "list.bullet.clipboard",
                                           description: Text("Create a mission and split the work into individual steps."))
                }
                ForEach(missions) { item in
                    MissionExecutionCard(entry: item)
                }
                .onDelete { offsets in
                    for index in offsets { try? CompassDeletionService.delete([missions[index]], from: context) }
                }
            }
            Section("Execution history") {
                if missionHistory.isEmpty {
                    Text("Mission creation, approval and completion history appears here.")
                        .foregroundStyle(.secondary)
                }
                ForEach(missionHistory.prefix(30)) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title).font(.subheadline.weight(.semibold))
                        Text(item.details).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Execution boundaries") {
                Text("The native mission runner tracks steps and progress on this iPhone. It does not claim to run autonomous agents, call external services, or execute actions without approval.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Agents")
    }

    private func createMission() {
        guard !cleanMission.isEmpty, cleanMission.count <= 100, !cleanSteps.isEmpty else { return }
        let checklist = cleanSteps.map { "[ ] " + $0 }.joined(separator: "\n")
        let entry = CompassEntry(moduleID: "agents", title: cleanMission, details: checklist, category: "Draft")
        context.insert(entry)
        recordMissionAction(entry, action: "Created")
        mission = ""
        objective = ""
    }

    private func recordMissionAction(_ entry: CompassEntry, action: String) {
        context.insert(CompassEntry(moduleID: "agents", title: entry.title,
                                    details: "\(action) at \(Date.now.formatted(date: .abbreviated, time: .shortened))",
                                    category: "History"))
    }
}

private struct MissionExecutionCard: View {
    @Environment(\.modelContext) private var context
    @Bindable var entry: CompassEntry
    @State private var newStep = ""

    private var steps: [String] {
        entry.details.components(separatedBy: .newlines).filter { !$0.isEmpty }
    }

    private var completedCount: Int {
        steps.filter { $0.hasPrefix("[x] ") }.count
    }

    private var progressPercent: Int {
        steps.isEmpty ? 0 : Int((Double(completedCount) / Double(steps.count) * 100).rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Mission name", text: $entry.title)
                .font(.headline)
                .onChange(of: entry.title) { _, value in
                    if value.count > 100 { entry.title = String(value.prefix(100)) }
                    entry.updatedAt = .now
                }
            HStack {
                Text(entry.category).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(progressPercent)%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            ProgressView(value: Double(progressPercent), total: 100)
            Text("\(completedCount) of \(steps.count) steps complete")
                .font(.caption).foregroundStyle(.secondary)
            if entry.category == "Draft" {
                Button("Request approval") {
                    entry.category = "Awaiting approval"
                    entry.updatedAt = .now
                    recordAction("Submitted for approval")
                }
                .buttonStyle(.borderedProminent)
            } else if entry.category == "Awaiting approval" {
                Label("Awaiting your approval", systemImage: "hourglass")
                    .font(.caption).foregroundStyle(.orange)
            } else {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 9) {
                        Button {
                            toggleStep(at: index)
                        } label: {
                            HStack(alignment: .top, spacing: 9) {
                                Image(systemName: step.hasPrefix("[x] ") ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(step.hasPrefix("[x] ") ? .green : .secondary)
                                Text(step.replacingOccurrences(of: "[ ] ", with: "").replacingOccurrences(of: "[x] ", with: ""))
                                    .strikethrough(step.hasPrefix("[x] "))
                                    .foregroundStyle(.primary)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        if entry.category == "In progress" {
                            Button(role: .destructive) { removeStep(at: index) } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                if entry.category == "In progress" {
                    HStack {
                        TextField("Add a mission step", text: $newStep)
                        Button("Add") { addStep() }
                            .disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                      newStep.count > 240 || steps.count >= 30)
                    }
                    Button("Reset checklist", role: .destructive) {
                        entry.details = steps.map {
                            "[ ] " + $0.replacingOccurrences(of: "[x] ", with: "").replacingOccurrences(of: "[ ] ", with: "")
                        }.joined(separator: "\n")
                        entry.category = "In progress"
                        entry.updatedAt = .now
                    }
                    .font(.caption)
                }
                if entry.category == "Complete" {
                    Label("Mission checklist complete", systemImage: "checkmark.seal.fill")
                        .font(.caption).foregroundStyle(.green)
                }
            }
        }
        .padding(.vertical, 5)
    }

    private func recordAction(_ action: String) {
        context.insert(CompassEntry(moduleID: "agents", title: entry.title,
                                    details: "\(action) at \(Date.now.formatted(date: .abbreviated, time: .shortened))",
                                    category: "History"))
    }

    private func addStep() {
        let clean = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 240, steps.count < 30,
              !steps.contains(where: {
                  $0.replacingOccurrences(of: "[ ] ", with: "").replacingOccurrences(of: "[x] ", with: "")
                    .localizedCaseInsensitiveCompare(clean) == .orderedSame
              }) else { return }
        entry.details += (entry.details.isEmpty ? "" : "\n") + "[ ] " + clean
        entry.updatedAt = .now
        newStep = ""
    }

    private func removeStep(at index: Int) {
        guard entry.category == "In progress", steps.indices.contains(index) else { return }
        var updated = steps
        updated.remove(at: index)
        entry.details = updated.joined(separator: "\n")
        entry.updatedAt = .now
        if updated.isEmpty { entry.category = "Draft" }
    }

    private func toggleStep(at index: Int) {
        guard entry.category == "In progress", steps.indices.contains(index) else { return }
        var updated = steps
        let current = updated[index]
        if current.hasPrefix("[x] ") {
            updated[index] = "[ ] " + String(current.dropFirst(4))
        } else {
            updated[index] = "[x] " + current.replacingOccurrences(of: "[ ] ", with: "")
        }
        entry.details = updated.joined(separator: "\n")
        entry.updatedAt = .now
        if !updated.isEmpty && updated.allSatisfy({ $0.hasPrefix("[x] ") }) {
            entry.category = "Complete"
            recordAction("Completed")
        }
    }
}
struct CompassToolsView: View {
    @State private var first = ""
    @State private var second = ""
    @State private var operation = "Add"
    @State private var fromUnit = "km"
    @State private var toUnit = "mi"
    @State private var tipBill = ""
    @State private var tipRate = 18.0
    @State private var partySize = 2
    @State private var percentagePart = ""
    @State private var percentageWhole = ""
    @State private var discountPrice = ""
    @State private var discountRate = 10.0
    @State private var fuelDistance = ""
    @State private var fuelEfficiency = ""
    @State private var fuelPrice = ""

    private var a: Double? { Double(first) }
    private var b: Double? { Double(second) }
    private var result: Double? {
        guard let a, a.isFinite else { return nil }
        switch operation {
        case "Add": guard let b, b.isFinite else { return nil }; return a+b
        case "Subtract": guard let b, b.isFinite else { return nil }; return a-b
        case "Multiply": guard let b, b.isFinite else { return nil }; return a*b
        case "Divide": guard let b, b.isFinite, b != 0 else { return nil }; return a/b
        default: return nil
        }
    }
    private var distance: Double? {
        guard let a, a.isFinite, abs(a) < 1_000_000_000 else { return nil }
        let meters: Double
        switch fromUnit { case "km": meters = a*1000; case "mi": meters = a*1609.344; case "m": meters = a; default: meters = a*0.3048 }
        switch toUnit { case "km": return meters/1000; case "mi": return meters/1609.344; case "m": return meters; default: return meters/0.3048 }
    }
    private var billValue: Double? {
        guard let value = Double(tipBill), value.isFinite, value >= 0, value < 1_000_000_000 else { return nil }
        return value
    }
    private var tipAmount: Double? { billValue.map { $0 * tipRate / 100 } }
    private var tipTotal: Double? { billValue.map { $0 * (1 + tipRate / 100) } }
    private var perPerson: Double? { tipTotal.map { $0 / Double(max(1, partySize)) } }
    private var percentage: Double? {
        guard let part = Double(percentagePart), let whole = Double(percentageWhole),
              part.isFinite, whole.isFinite, whole != 0 else { return nil }
        return part / whole * 100
    }
    private var discountValue: Double? {
        guard let price = Double(discountPrice), price.isFinite, price >= 0, price < 1_000_000_000 else { return nil }
        return price
    }
    private var savings: Double? { discountValue.map { $0 * discountRate / 100 } }
    private var discountedTotal: Double? { discountValue.map { $0 * (1 - discountRate / 100) } }
    private var gallonsNeeded: Double? {
        guard let miles = Double(fuelDistance), let mpg = Double(fuelEfficiency),
              miles.isFinite, mpg.isFinite, miles >= 0, mpg > 0, miles < 1_000_000_000, mpg < 1_000_000 else { return nil }
        return miles / mpg
    }
    private var estimatedFuelCost: Double? {
        guard let gallonsNeeded, let price = Double(fuelPrice), price.isFinite, price >= 0 else { return nil }
        return gallonsNeeded * price
    }

    var body: some View {
        Form {
            Section("Calculator") {
                TextField("First number", text: $first).keyboardType(.decimalPad)
                Picker("Operation", selection: $operation) {
                    ForEach(["Add","Subtract","Multiply","Divide"], id: \.self) { Text($0) }
                }
                TextField("Second number", text: $second).keyboardType(.decimalPad)
                LabeledContent("Result", value: result.map { $0.formatted(.number.precision(.fractionLength(0...6))) } ?? "Enter valid numbers")
            }
            Section("Distance converter") {
                TextField("Distance", text: $first).keyboardType(.decimalPad)
                Picker("From", selection: $fromUnit) {
                    ForEach(["km","mi","m","ft"], id: \.self) { Text($0) }
                }
                Picker("To", selection: $toUnit) {
                    ForEach(["km","mi","m","ft"], id: \.self) { Text($0) }
                }
                LabeledContent("Converted", value: distance.map { "\($0.formatted(.number.precision(.fractionLength(0...6)))) \(toUnit)" } ?? "Enter a valid distance")
            }
            Section("Tip and bill split") {
                TextField("Bill amount", text: $tipBill).keyboardType(.decimalPad)
                LabeledContent("Tip rate", value: "\(Int(tipRate))%")
                Slider(value: $tipRate, in: 0...30, step: 1)
                Stepper("Split between \(partySize) people", value: $partySize, in: 1...30)
                LabeledContent("Tip amount", value: tipAmount.map { $0.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")) } ?? "Enter bill")
                LabeledContent("Total with tip", value: tipTotal.map { $0.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")) } ?? "Enter bill")
                LabeledContent("Per person", value: perPerson.map { $0.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")) } ?? "Enter bill")
            }
            Section("Percentage calculator") {
                TextField("Part", text: $percentagePart).keyboardType(.decimalPad)
                TextField("Whole", text: $percentageWhole).keyboardType(.decimalPad)
                LabeledContent("Percentage", value: percentage.map { "\($0.formatted(.number.precision(.fractionLength(0...4))))%" } ?? "Enter valid values")
            }
            Section("Discount calculator") {
                TextField("Original price", text: $discountPrice).keyboardType(.decimalPad)
                LabeledContent("Discount", value: "\(Int(discountRate))%")
                Slider(value: $discountRate, in: 0...100, step: 1)
                LabeledContent("You save", value: savings.map { $0.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")) } ?? "Enter price")
                LabeledContent("Price after discount", value: discountedTotal.map { $0.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")) } ?? "Enter price")
            }
            Section("Fuel cost estimator") {
                TextField("Trip distance in miles", text: $fuelDistance).keyboardType(.decimalPad)
                TextField("Vehicle MPG", text: $fuelEfficiency).keyboardType(.decimalPad)
                TextField("Fuel price per gallon", text: $fuelPrice).keyboardType(.decimalPad)
                LabeledContent("Estimated gallons", value: gallonsNeeded.map { $0.formatted(.number.precision(.fractionLength(0...2))) } ?? "Enter trip and MPG")
                LabeledContent("Estimated fuel cost", value: estimatedFuelCost.map { $0.formatted(.currency(code: Locale.current.currency?.identifier ?? "USD")) } ?? "Enter fuel price")
            }
            Section("Calculator limits") {
                Text("Results are estimates based on the values entered. Fuel estimates do not account for traffic, route changes, load, or driving conditions.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Tools")
    }
}
struct CompassSystemView: View {
    @AppStorage("compass.native.haptics") private var haptics = true
    @AppStorage("compass.native.confirmDestructive") private var confirmDelete = true
    @AppStorage("compass.native.lockOnBackground") private var lockOnBackground = true
    var body: some View {
        Form {
            Section("App preferences") {
                Toggle("Haptic feedback preference", isOn: $haptics)
                Toggle("Confirm destructive actions", isOn: $confirmDelete)
                Toggle("Lock private memory when leaving", isOn: $lockOnBackground)
            }
            Section("Device") {
                LabeledContent("App", value: "Compass Native")
                LabeledContent("Storage", value: "On-device SwiftData")
                LabeledContent("Network", value: "No web runtime in this target")
            }
            Section {
                Text("These preferences are stored on this iPhone. Destructive-action confirmation is shared with workspace record deletion. Haptic feedback is a saved preference and is not yet applied to every control.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("System")
    }
}

struct CompassSecurityView: View {
    @State private var status = "Device authentication has not been tested."
    var body: some View {
        Form {
            Section("Device protection") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                Button("Test Face ID or device passcode") {
                    let context = LAContext()
                    var error: NSError?
                    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
                        status = error?.localizedDescription ?? "Device authentication is unavailable."
                        return
                    }
                    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Verify your identity to test Compass device protection.") { success, authError in
                        DispatchQueue.main.async {
                            status = success ? "Device authentication succeeded." : (authError?.localizedDescription ?? "Authentication was not completed.")
                        }
                    }
                }
            }
            Section("Privacy") {
                Label("Local workspace records remain on this device", systemImage: "iphone")
                Label("No credentials are stored by this screen", systemImage: "key.horizontal")
                Label("Online integrations require separate setup and consent", systemImage: "hand.raised")
            }
            Section {
                Text("This is a device-authentication check, not a full security audit or account-protection system.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Security")
    }
}

private extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        let components = dateComponents([.year, .month], from: date)
        return self.date(from: components) ?? date
    }
}
