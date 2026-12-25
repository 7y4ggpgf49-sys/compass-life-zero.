import SwiftUI
import HealthKit
import Charts
import SwiftData

struct CompassHealthDay: Identifiable {
    let date: Date
    let steps: Double?
    let activeEnergy: Double?
    let exerciseMinutes: Double?
    var id: Date { date }
}

@MainActor
final class CompassHealthReader: ObservableObject {
    @Published private(set) var days: [CompassHealthDay] = []
    @Published private(set) var status = "Health data has not been requested."
    @Published private(set) var loading = false
    private let store = HKHealthStore()

    func load(days count: Int = 7) async {
        guard !loading else { return }
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "Apple Health is unavailable on this device."
            return
        }
        guard let steps = HKObjectType.quantityType(forIdentifier: .stepCount),
              let energy = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned),
              let exercise = HKObjectType.quantityType(forIdentifier: .appleExerciseTime) else {
            status = "Required Health metrics are unavailable."
            return
        }
        loading = true
        defer { loading = false }
        do {
            try await store.requestAuthorization(toShare: [], read: [steps, energy, exercise])
            async let stepRows = totals(for: steps, unit: .count(), days: count)
            async let energyRows = totals(for: energy, unit: .kilocalorie(), days: count)
            async let exerciseRows = totals(for: exercise, unit: .minute(), days: count)
            let (s, e, x) = try await (stepRows, energyRows, exerciseRows)
            let calendar = Calendar.current
            let dates = (0..<count).compactMap {
                calendar.date(byAdding: .day, value: -count + 1 + $0, to: calendar.startOfDay(for: .now))
            }
            self.days = dates.map { day in
                CompassHealthDay(date: day, steps: s[day], activeEnergy: e[day], exerciseMinutes: x[day])
            }
            status = "Showing locally read Apple Health totals for the last \(count) days. Missing or denied values stay blank."
        } catch {
            status = "Health data could not be read. Review Apple Health permissions."
        }
    }

    private func totals(for type: HKQuantityType, unit: HKUnit, days count: Int) async throws -> [Date: Double] {
        let calendar = Calendar.current
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now))!
        let start = calendar.date(byAdding: .day, value: -count + 1, to: calendar.startOfDay(for: .now))!
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: type,
                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end, options: []),
                options: .cumulativeSum,
                anchorDate: start,
                intervalComponents: DateComponents(day: 1)
            )
            query.initialResultsHandler = { _, collection, error in
                if let error { continuation.resume(throwing: error); return }
                var result: [Date: Double] = [:]
                collection?.enumerateStatistics(from: start, to: end) { stat, _ in
                    if let quantity = stat.sumQuantity() {
                        let value = quantity.doubleValue(for: unit)
                        if value.isFinite && value >= 0 { result[calendar.startOfDay(for: stat.startDate)] = value }
                    }
                }
                continuation.resume(returning: result)
            }
            store.execute(query)
        }
    }
}

struct CompassHealthView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @AppStorage("compass.health.stepTarget") private var stepTarget = 8000
    @AppStorage("compass.health.exerciseTarget") private var exerciseTarget = 30
    @AppStorage("compass.health.proteinTarget") private var proteinTarget = 160
    @StateObject private var reader = CompassHealthReader()
    @State private var rangeDays = 7
    @State private var workoutName = ""
    @State private var workoutMinutes = "30"
    @State private var mealName = ""
    @State private var mealProtein = "25"
    @State private var mealCalories = ""
    @State private var logStatus = "Workout and nutrition entries are manual logs."
    @State private var customGoalTitle = ""
    @State private var customGoalMetric = "Steps"
    @State private var customGoalTarget = "8000"
    @State private var editingCustomGoal: CompassEntry?

    private var customGoals: [CompassEntry] {
        all.filter { $0.moduleID == "health" && $0.category == "HealthGoal" }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    private func average(_ values: [Double?]) -> String {
        let present = values.compactMap { $0 }
        guard !present.isEmpty else { return "No readable data" }
        return Int(present.reduce(0, +) / Double(present.count)).formatted()
    }

    private var bestStepsDay: CompassHealthDay? {
        reader.days.filter { $0.steps != nil }.max { ($0.steps ?? 0) < ($1.steps ?? 0) }
    }

    private var stepGoalSummary: CompassHealthGoalSummary {
        CompassHealthAnalytics.summarize(
            reader.days.map { CompassHealthMetricPoint(date: $0.date, value: $0.steps) },
            target: Double(stepTarget)
        )
    }

    private var exerciseGoalSummary: CompassHealthGoalSummary {
        CompassHealthAnalytics.summarize(
            reader.days.map { CompassHealthMetricPoint(date: $0.date, value: $0.exerciseMinutes) },
            target: Double(exerciseTarget)
        )
    }

    var body: some View {
        List {
            Section {
                Text(reader.status).font(.footnote).foregroundStyle(.secondary)
                Picker("History range", selection: $rangeDays) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                }
                .pickerStyle(.segmented)
                Button {
                    Task { await reader.load(days: rangeDays) }
                } label: {
                    Label(reader.loading ? "Reading Apple Health…" : "Allow and refresh Health data", systemImage: "heart.text.square")
                }
                .disabled(reader.loading)
            }
            Section("Daily targets") {
                Stepper("Steps: \(stepTarget.formatted())", value: $stepTarget, in: 1000...30000, step: 500)
                Stepper("Exercise minutes: \(exerciseTarget)", value: $exerciseTarget, in: 5...180, step: 5)
                Stepper("Protein grams: \(proteinTarget)", value: $proteinTarget, in: 20...300, step: 5)
                Text("Targets are saved on this iPhone. Protein is based on meals you manually log below.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Today's logged protein", value: "\(Int(todayProtein)) / \(proteinTarget) g")
                ProgressView(value: min(1, todayProtein / Double(max(1, proteinTarget))))
            }
            Section("Custom Health goals") {
                TextField("Goal name", text: $customGoalTitle)
                Picker("Metric", selection: $customGoalMetric) {
                    ForEach(["Steps", "Exercise minutes", "Protein grams"], id: \.self) { Text($0) }
                }
                TextField("Target", text: $customGoalTarget).keyboardType(.decimalPad)
                Button(editingCustomGoal == nil ? "Save custom goal" : "Update custom goal") { saveCustomGoal() }
                    .disabled(customGoalTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedCustomGoalTarget == nil)
                if editingCustomGoal != nil {
                    Button("Cancel editing", role: .cancel) {
                        editingCustomGoal = nil
                        customGoalTitle = ""
                        customGoalTarget = "8000"
                    }
                }
                if customGoals.isEmpty {
                    Text("No custom goals yet. Add a named target above.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(customGoals) { goal in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(goal.title).font(.headline)
                            Spacer()
                            Button("Edit") {
                                editingCustomGoal = goal
                                customGoalTitle = goal.title
                                customGoalMetric = goal.details
                                customGoalTarget = String(goal.amount ?? 0)
                            }.font(.caption)
                        }
                        Text(goal.details).font(.caption).foregroundStyle(.secondary)
                        if let current = customGoalCurrentValue(goal), let target = goal.amount, target > 0 {
                            ProgressView(value: min(1, max(0, current / target)))
                            Text("Today: \(current.formatted()) / \(target.formatted())")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("Target: \((goal.amount ?? 0).formatted()) · Refresh Health data or log nutrition to track progress.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { try? CompassDeletionService.delete([goal], from: context) }
                    }
                }
            }
            Section("Daily log verification") {
                LabeledContent("Workout minutes logged", value: "\(Int(todayWorkoutMinutes)) / \(exerciseTarget) min")
                ProgressView(value: min(1, todayWorkoutMinutes / Double(max(1, exerciseTarget))))
                LabeledContent("Protein logged", value: "\(Int(todayProtein)) / \(proteinTarget) g")
                ProgressView(value: min(1, todayProtein / Double(max(1, proteinTarget))))
                Text(logStatus).font(.caption).foregroundStyle(.secondary)
                Text("These totals verify entries saved in Compass. They do not independently verify food intake or exercise performance.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Log workout") {
                TextField("Workout name", text: $workoutName)
                TextField("Minutes", text: $workoutMinutes).keyboardType(.numberPad)
                Button("Save workout") { saveWorkout() }
                    .disabled(workoutName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedWorkoutMinutes == nil)
                ForEach(workouts.prefix(5)) { item in
                    LabeledContent(item.title, value: "\(Int(item.amount ?? 0)) min")
                }
            }
            Section("Nutrition log") {
                TextField("Meal or food", text: $mealName)
                TextField("Protein grams", text: $mealProtein).keyboardType(.decimalPad)
                TextField("Calories (optional)", text: $mealCalories).keyboardType(.numberPad)
                Button("Save meal") { saveMeal() }
                    .disabled(mealName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedMealProtein == nil)
                ForEach(meals.prefix(5)) { item in
                    LabeledContent(item.title, value: "\(Int(item.amount ?? 0)) g protein")
                }
            }
            if !reader.days.isEmpty {
                Section("Period averages") {
                    LabeledContent("Average steps", value: average(reader.days.map(\.steps)))
                    LabeledContent("Average active energy", value: average(reader.days.map(\.activeEnergy)) + " kcal")
                    LabeledContent("Average exercise", value: average(reader.days.map(\.exerciseMinutes)) + " min")
                    LabeledContent("Step goal", value: "\(stepGoalSummary.daysMeetingTarget) / \(stepGoalSummary.recordedDays) days met")
                    LabeledContent("Exercise goal", value: "\(exerciseGoalSummary.daysMeetingTarget) / \(exerciseGoalSummary.recordedDays) days met")
                    if let rate = stepGoalSummary.completionRate {
                        LabeledContent("Step goal success rate", value: rate.formatted(.percent.precision(.fractionLength(0))))
                    }
                    if let rate = exerciseGoalSummary.completionRate {
                        LabeledContent("Exercise goal success rate", value: rate.formatted(.percent.precision(.fractionLength(0))))
                    }
                    if let bestStepsDay {
                        LabeledContent("Highest step day", value: bestStepsDay.date.formatted(date: .abbreviated, time: .omitted))
                        LabeledContent("Best step count", value: Int(bestStepsDay.steps ?? 0).formatted())
                    }
                }
                Section("Steps") {
                    Chart(reader.days) { day in
                        BarMark(x: .value("Day", day.date, unit: .day), y: .value("Steps", day.steps ?? 0))
                    }
                    .frame(height: 150)
                    ForEach(reader.days) { day in
                        LabeledContent(day.date.formatted(date: .abbreviated, time: .omitted),
                                       value: day.steps.map { Int($0).formatted() } ?? "No readable data")
                    }
                }
                Section("Active energy") {
                    Chart(reader.days) { day in
                        BarMark(x: .value("Day", day.date, unit: .day), y: .value("Energy", day.activeEnergy ?? 0))
                    }
                    .frame(height: 140)
                    ForEach(reader.days) { day in
                        LabeledContent(day.date.formatted(date: .abbreviated, time: .omitted),
                                       value: day.activeEnergy.map { "\(Int($0)) kcal" } ?? "No readable data")
                    }
                }
                Section("Exercise minutes") {
                    Chart(reader.days) { day in
                        LineMark(x: .value("Day", day.date, unit: .day), y: .value("Minutes", day.exerciseMinutes ?? 0))
                            .interpolationMethod(.catmullRom)
                        PointMark(x: .value("Day", day.date, unit: .day), y: .value("Minutes", day.exerciseMinutes ?? 0))
                    }
                    .frame(height: 140)
                    ForEach(reader.days) { day in
                        LabeledContent(day.date.formatted(date: .abbreviated, time: .omitted),
                                       value: day.exerciseMinutes.map { "\(Int($0)) min" } ?? "No readable data")
                    }
                }
            }
            if !reader.days.isEmpty {
                Section("Export") {
                    ShareLink(item: healthCSV) {
                        Label("Share Health history as CSV", systemImage: "square.and.arrow.up")
                    }
                    Text("The export contains dates and locally readable step, active-energy and exercise totals. Review the destination before sharing.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                Text("Read-only access. Compass does not write to Apple Health or upload health records. Health permission is requested only when you tap the button. Averages use days with readable values.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Health")
    }

    private var workouts: [CompassEntry] {
        all.filter { $0.moduleID == "health" && $0.category == "Workout" }
            .sorted { $0.createdAt > $1.createdAt }
    }
    private var meals: [CompassEntry] {
        all.filter { $0.moduleID == "health" && $0.category == "Meal" }
            .sorted { $0.createdAt > $1.createdAt }
    }
    private var todayProtein: Double {
        let start = Calendar.current.startOfDay(for: .now)
        return meals.filter { $0.createdAt >= start }.compactMap(\.amount).reduce(0, +)
    }
    private var todayWorkoutMinutes: Double {
        let start = Calendar.current.startOfDay(for: .now)
        return workouts.filter { $0.createdAt >= start }.compactMap(\.amount).reduce(0, +)
    }
    private var parsedWorkoutMinutes: Double? {
        guard let value = Double(workoutMinutes), value.isFinite, value > 0, value <= 1440 else { return nil }
        return value
    }
    private var parsedMealProtein: Double? {
        guard let value = Double(mealProtein), value.isFinite, value >= 0, value <= 500 else { return nil }
        return value
    }
    private func customGoalCurrentValue(_ goal: CompassEntry) -> Double? {
        switch goal.details {
        case "Steps":
            return reader.days.first(where: { Calendar.current.isDateInToday($0.date) })?.steps
        case "Exercise minutes":
            return reader.days.first(where: { Calendar.current.isDateInToday($0.date) })?.exerciseMinutes
        case "Protein grams":
            return todayProtein
        default:
            return nil
        }
    }

    private var parsedCustomGoalTarget: Double? {
        guard let value = Double(customGoalTarget.trimmingCharacters(in: .whitespacesAndNewlines)),
              value.isFinite, value > 0, value <= 1_000_000_000 else { return nil }
        return value
    }

    private func saveCustomGoal() {
        guard let target = parsedCustomGoalTarget else { return }
        let name = customGoalTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 120 else { return }
        if let existing = editingCustomGoal {
            existing.title = name
            existing.details = customGoalMetric
            existing.amount = target
            existing.updatedAt = .now
        } else {
            context.insert(CompassEntry(
                moduleID: "health",
                title: name,
                details: customGoalMetric,
                category: "HealthGoal",
                amount: target
            ))
        }
        do {
            try context.save()
            editingCustomGoal = nil
            customGoalTitle = ""
            customGoalTarget = "8000"
            logStatus = "Custom Health goal saved locally."
        } catch {
            logStatus = "Could not save the custom Health goal."
        }
    }

    private func saveWorkout() {
        guard let minutes = parsedWorkoutMinutes else { return }
        let name = workoutName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 120 else { return }
        context.insert(CompassEntry(moduleID: "health", title: name, details: "Manual workout log",
                                    category: "Workout", amount: minutes))
        CompassNativeHaptics.success()
        logStatus = "Workout saved. Today's total now includes this entry."
        workoutName = ""
        workoutMinutes = "30"
    }
    private func saveMeal() {
        guard let protein = parsedMealProtein else { return }
        let name = mealName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 160 else { return }
        let calories = Int(mealCalories).flatMap { (0...10000).contains($0) ? $0 : nil }
        let details = calories.map { "Calories: \($0)" } ?? "Calories not recorded"
        context.insert(CompassEntry(moduleID: "health", title: name, details: details,
                                    category: "Meal", amount: protein))
        CompassNativeHaptics.success()
        logStatus = "Meal saved. Today's protein total now includes this entry."
        mealName = ""
        mealProtein = "25"
        mealCalories = ""
    }

    private var healthCSV: String {
        let header = "Date,Steps,Active Energy kcal,Exercise Minutes"
        let rows = reader.days.map { day in
            [
                day.date.ISO8601Format(),
                day.steps.map { String(Int($0)) } ?? "",
                day.activeEnergy.map { String(Int($0)) } ?? "",
                day.exerciseMinutes.map { String(Int($0)) } ?? ""
            ].joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n")
    }
}
