import SwiftUI
import SwiftData

struct CompassPlanningFocusView: View {
    @Query private var entries: [CompassEntry]
    @State private var range = "7 days"
    @State private var includeCompleted = false

    private var tasks: [CompassEntry] {
        let start = Calendar.current.startOfDay(for: .now)
        let days = range == "Today" ? 1 : (range == "7 days" ? 7 : 30)
        let end = Calendar.current.date(byAdding: .day, value: days, to: start) ?? .distantFuture
        return entries.filter { entry in
            guard entry.moduleID == "planning", entry.category.hasPrefix("Task|"), includeCompleted || !entry.isComplete else { return false }
            let parts = entry.category.components(separatedBy: "|")
            guard parts.count > 1, let due = ISO8601DateFormatter().date(from: parts[1]) else { return false }
            return due >= start && due < end
        }.sorted { dueDate($0) < dueDate($1) }
    }
    private func dueDate(_ entry: CompassEntry) -> Date {
        let parts = entry.category.components(separatedBy: "|")
        return parts.count > 1 ? ISO8601DateFormatter().date(from: parts[1]) ?? entry.createdAt : entry.createdAt
    }

    var body: some View {
        List {
            Section("Focus window") {
                Picker("Range", selection: $range) {
                    Text("Today").tag("Today")
                    Text("7 days").tag("7 days")
                    Text("30 days").tag("30 days")
                }.pickerStyle(.segmented)
                Toggle("Include completed tasks", isOn: $includeCompleted)
                LabeledContent("Tasks in range", value: tasks.count.formatted())
                LabeledContent("High priority", value: tasks.filter { $0.category.contains("|High") }.count.formatted())
            }
            Section("Agenda") {
                if tasks.isEmpty {
                    ContentUnavailableView("No tasks in this window", systemImage: "calendar",
                        description: Text("Add a dated task in Planning or widen the focus range."))
                }
                ForEach(tasks) { task in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(task.title).font(.headline).strikethrough(task.isComplete)
                            Spacer()
                            if task.isComplete { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                        }
                        Text(dueDate(task).formatted(date: .complete, time: .omitted))
                            .font(.caption).foregroundStyle(.secondary)
                        if !task.details.isEmpty { Text(task.details).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            Section("Planning metrics") {
                let completed = entries.filter { $0.moduleID == "planning" && $0.isComplete }.count
                let total = entries.filter { $0.moduleID == "planning" && $0.category.hasPrefix("Task|") }.count
                LabeledContent("Completed tasks", value: completed.formatted())
                LabeledContent("Completion rate", value: total == 0 ? "0%" : "\\(Int(Double(completed) / Double(total) * 100))%")
                LabeledContent("Goals", value: entries.filter { $0.moduleID == "planning" && $0.category == "Goal" }.count.formatted())
            }
        }
        .navigationTitle("Planning focus")
    }
}
