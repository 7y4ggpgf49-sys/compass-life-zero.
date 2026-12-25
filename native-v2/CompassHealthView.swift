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

    func load() async {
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
            async let stepRows = totals(for: steps, unit: .count())
            async let energyRows = totals(for: energy, unit: .kilocalorie())
            async let exerciseRows = totals(for: exercise, unit: .minute())
            let (s, e, x) = try await (stepRows, energyRows, exerciseRows)
            let calendar = Calendar.current
            let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: -6 + $0, to: calendar.startOfDay(for: .now)) }
            days = dates.map { day in
                CompassHealthDay(date: day, steps: s[day], activeEnergy: e[day], exerciseMinutes: x[day])
            }
            status = "Showing locally read Apple Health totals for the last seven days. Missing or denied values stay blank."
        } catch {
            status = "Health data could not be read. Review Apple Health permissions."
        }
    }

    private func totals(for type: HKQuantityType, unit: HKUnit) async throws -> [Date: Double] {
        let calendar = Calendar.current
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now))!
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: .now))!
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
    var body: some View {
        List {
            Section {
                Text(reader.status).font(.footnote).foregroundStyle(.secondary)
                Button {
                    Task { await reader.load() }
                } label: {
                    Label(reader.loading ? "Reading Apple Health…" : "Allow and refresh Health data", systemImage: "heart.text.square")
                }
                .disabled(reader.loading)
            }
            if !reader.days.isEmpty {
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
                Section("Activity") {
                    ForEach(reader.days) { day in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(day.date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                            LabeledContent("Active energy", value: day.activeEnergy.map { "\(Int($0)) kcal" } ?? "No readable data")
                            LabeledContent("Exercise", value: day.exerciseMinutes.map { "\(Int($0)) min" } ?? "No readable data")
                        }
                    }
                }
            }
            Section {
                Text("Read-only access. Compass does not write to Apple Health or upload health records. Health permission is requested only when you tap the button.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Health")
    }
}
