import SwiftUI
import HealthKit
import Charts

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
    @StateObject private var reader = CompassHealthReader()
    @State private var rangeDays = 7

    private func average(_ values: [Double?]) -> String {
        let present = values.compactMap { $0 }
        guard !present.isEmpty else { return "No readable data" }
        return Int(present.reduce(0, +) / Double(present.count)).formatted()
    }

    private var bestStepsDay: CompassHealthDay? {
        reader.days.filter { $0.steps != nil }.max { ($0.steps ?? 0) < ($1.steps ?? 0) }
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
            if !reader.days.isEmpty {
                Section("Period averages") {
                    LabeledContent("Average steps", value: average(reader.days.map(\.steps)))
                    LabeledContent("Average active energy", value: average(reader.days.map(\.activeEnergy)) + " kcal")
                    LabeledContent("Average exercise", value: average(reader.days.map(\.exerciseMinutes)) + " min")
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
