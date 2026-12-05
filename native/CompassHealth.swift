import SwiftUI
import HealthKit
import UniformTypeIdentifiers

// Add this file to a new iOS SwiftUI app target (iOS 17+).
// Enable the HealthKit capability and supply NSHealthShareUsageDescription.
struct DailyHealth: Codable {
    let date: String
    var steps: Double?
    var activeEnergyKcal: Double?
    var exerciseMinutes: Double?
}
struct HealthExport: Codable { let version: Int; let days: [DailyHealth] }
struct JSONExport: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
@MainActor final class HealthReader: ObservableObject {
    private let store = HKHealthStore()
    private let metrics: [(HKQuantityTypeIdentifier, HKUnit)] = [
        (.stepCount, .count()), (.activeEnergyBurned, .kilocalorie()), (.appleExerciseTime, .minute())
    ]
    func export() async throws -> Data {
        guard HKHealthStore.isHealthDataAvailable() else { throw CocoaError(.featureUnsupported) }
        let types = metrics.compactMap { HKQuantityType.quantityType(forIdentifier: $0.0) }
        try await store.requestAuthorization(toShare: [], read: Set<HKObjectType>(types.map { $0 as HKObjectType }))
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .day, value: -29, to: today)!
        let end = cal.date(byAdding: .day, value: 1, to: today)!
        let fmt = DateFormatter()
        fmt.calendar = cal; fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = cal.timeZone; fmt.dateFormat = "yyyy-MM-dd"
        var rows: [String: DailyHealth] = [:]
        for (identifier, unit) in metrics {
            guard let type = HKQuantityType.quantityType(forIdentifier: identifier) else { continue }
            let values = try await totals(type: type, unit: unit, start: start, end: end)
            for (day, value) in values {
                let date = fmt.string(from: day)
                var row = rows[date] ?? DailyHealth(date: date)
                switch identifier {
                case .stepCount: row.steps = value
                case .activeEnergyBurned: row.activeEnergyKcal = value
                case .appleExerciseTime: row.exerciseMinutes = value
                default: break
                }
                rows[date] = row
            }
        }
        let output = HealthExport(version: 1, days: rows.values.sorted { $0.date < $1.date })
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(output)
    }
    private func totals(type: HKQuantityType, unit: HKUnit, start: Date, end: Date) async throws -> [(Date, Double)] {
        try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
            let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate,
                options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, result, error in
                if let error = error { continuation.resume(throwing: error); return }
                var values: [(Date, Double)] = []
                result?.enumerateStatistics(from: start, to: end.addingTimeInterval(-1)) { stat, _ in
                    if let quantity = stat.sumQuantity() { values.append((stat.startDate, quantity.doubleValue(for: unit))) }
                }
                continuation.resume(returning: values)
            }
            store.execute(query)
        }
    }
}
@main struct CompassHealthApp: App {
    var body: some Scene { WindowGroup { HealthExportView() } }
}
struct HealthExportView: View {
    @StateObject private var reader = HealthReader()
    @State private var document = JSONExport(data: Data())
    @State private var showing = false
    @State private var busy = false
    @State private var status = "Choose which read-only Health data to share."
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Compass Health").font(.largeTitle.bold())
            Text("Export up to 30 days of steps, active energy, and exercise minutes to a local file. Missing data stays missing. Nothing is uploaded.")
            Button(busy ? "Reading…" : "Export Health data") {
                busy = true
                Task {
                    defer { busy = false }
                    do { document = JSONExport(data: try await reader.export()); showing = true }
                    catch { status = "Health data could not be read. Review permissions." }
                }
            }.disabled(busy)
            Text(status).font(.footnote)
            Spacer()
        }.padding().fileExporter(isPresented: $showing, document: document, contentType: .json,
            defaultFilename: "compass-health") { result in
                switch result {
                case .success: status = "Exported. Import the file in Compass > Health and fitness. Delete the unencrypted export when no longer needed."
                case .failure: status = "Export failed."
                }
            }
    }
}
