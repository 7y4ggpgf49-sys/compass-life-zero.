import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import Foundation

private struct HealthDay: Identifiable, Sendable {
    let id: String
    let day: Date
    let category: String
    let amount: Int
}

private struct HealthPreview: Sendable {
    let rows: [HealthDay]
    let skipped: Int
    let duplicates: Int
}

private final class HealthXMLReader: NSObject, XMLParserDelegate {
    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ reason: String) { errorDescription = reason }
    }

    private var root = false
    private var depth = 0
    private var elements = 0
    private var records = 0
    private var skipped = 0
    private var duplicates = 0
    private var failure: Failure?
    private var seen = Set<String>()
    private var totals: [String: (Date, String, Double)] = [:]
    private let calendar = Calendar.current
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss Z"
        return f
    }()

    static func read(_ url: URL) throws -> HealthPreview {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var data = Data()
        while let part = try file.read(upToCount: 512 * 1024), !part.isEmpty {
            try Task.checkCancellation()
            guard data.count + part.count <= 64 * 1024 * 1024 else {
                throw Failure("The extracted XML exceeds the 64 MiB import limit.")
            }
            data.append(part)
        }
        // Apple's internal element declarations are permitted, custom entities are not.
        guard !data.contains(0), data.range(of: Data("<!ENTITY".utf8)) == nil,
              String(data: data, encoding: .utf8) != nil else {
            throw Failure("Use a UTF-8 Apple Health XML export without custom entities.")
        }
        let reader = HealthXMLReader()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = reader
        let parsed = parser.parse()
        if let failure = reader.failure { throw failure }
        guard parsed, reader.root, reader.depth == 0 else { throw Failure("Invalid Apple Health XML at line \(parser.lineNumber).") }
        let rows: [HealthDay] = reader.totals.compactMap { key, entry -> HealthDay? in
            guard entry.2.isFinite, entry.2 >= 0.5, entry.2 <= 10_000_000 else { return nil }
            return HealthDay(id: key, day: entry.0, category: entry.1, amount: Int(entry.2.rounded()))
        }.sorted { $0.day == $1.day ? $0.category < $1.category : $0.day > $1.day }
        guard !rows.isEmpty else { throw Failure("No supported full-unit measurements found. Choose the extracted export.xml file.") }
        return HealthPreview(rows: rows, skipped: reader.skipped, duplicates: reader.duplicates)
    }

    private func fail(_ parser: XMLParser, _ reason: String) {
        failure = Failure(reason)
        parser.abortParsing()
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes a: [String: String]) {
        depth += 1
        elements += 1
        guard depth <= 40, elements <= 500_000, a.count <= 64, !Task.isCancelled else {
            fail(parser, "Import stopped at the XML safety limit or cancelled."); return
        }
        if depth == 1 {
            guard name == "HealthData" else { fail(parser, "Expected an Apple Health export.xml file."); return }
            root = true
        }
        guard depth == 2, name == "Record" else { return }
        records += 1
        guard records <= 150_000 else { fail(parser, "The file exceeds 150,000 records."); return }
        guard let type = a["type"], let unit = a["unit"], let raw = a["value"], let value = Double(raw),
              value.isFinite, value >= 0, value <= 10_000_000 else { skipped += 1; return }
        let category: String
        let quantity: Double
        switch (type, unit) {
        case ("HKQuantityTypeIdentifierDietaryWater", "mL"): category = "Water (oz)"; quantity = value / 29.5735295625
        case ("HKQuantityTypeIdentifierDietaryWater", "L"): category = "Water (oz)"; quantity = value * 1000 / 29.5735295625
        case ("HKQuantityTypeIdentifierDietaryWater", "fl_oz_us"): category = "Water (oz)"; quantity = value
        case ("HKQuantityTypeIdentifierDietaryProtein", "g"): category = "Protein (g)"; quantity = value
        case ("HKQuantityTypeIdentifierDietaryEnergyConsumed", "kcal"): category = "Calories"; quantity = value
        case ("HKQuantityTypeIdentifierAppleExerciseTime", "min"): category = "Training (min)"; quantity = value
        default: skipped += 1; return
        }
        guard let start = a["startDate"], let end = a["endDate"], start.utf8.count < 40, end.utf8.count < 40,
              let timestamp = formatter.date(from: start), let finish = formatter.date(from: end),
              timestamp <= finish, finish <= Date() else { skipped += 1; return }
        let signature = "\(category)|\(timestamp.timeIntervalSince1970)|\(finish.timeIntervalSince1970)|\(quantity)"
        guard seen.insert(signature).inserted else { duplicates += 1; return }
        let day = calendar.startOfDay(for: timestamp)
        let key = "apple-health:\(DailyHabit.key(day)):\(category)"
        let sum = (totals[key]?.2 ?? 0) + quantity
        guard sum <= 10_000_000 else { fail(parser, "A daily total exceeds the log limit."); return }
        totals[key] = (day, category, sum)
        if totals.count > 10_000 { fail(parser, "More than 10,000 daily totals. No records were saved.") }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        depth -= 1
    }
}

struct HealthXMLImport: View {
    @Environment(\.modelContext) private var context
    @State private var picking = false
    @State private var loading = false
    @State private var pending: [HealthDay] = []
    @State private var message = ""
    @State private var confirm = false

    var body: some View {
        CompassList {
            if !pending.isEmpty {
                let groups = Dictionary(grouping:pending,by:\.category)
                VStack(alignment:.leading,spacing:6) {
                    Text("Days by category in this import").font(.headline)
                    ForEach(groups.keys.sorted(),id:\.self) { name in
                        let count = groups[name]?.count ?? 0
                        ProgressView(value:Double(count),total:Double(pending.count)) { Text(name) }
                            currentValueLabel: { Text(String(count)) }
                    }
                }.padding().compassCard()
            }
            Section("Apple Health XML") {
                Text("Extract export.xml from your Health export. Up to 64 MiB and 150,000 records. Reads water, protein, dietary calories and exercise minutes locally.")
                Text("Compass rounds daily totals in the current time zone. It skips existing log categories on matching dates. Overlapping devices can inflate totals. Review before saving.").font(.caption)
                Button("Choose XML file") { picking = true }.disabled(loading)
                if loading { ProgressView("Reading on device…") }
                if !message.isEmpty { Text(message) }
            }
            if !pending.isEmpty {
                Section("Preview • \(pending.count) entries") {
                    Button("Review import") { confirm = true }
                    Button("Discard preview", role: .cancel) { pending = []; message = "" }
                    ForEach(pending) { row in
                        VStack(alignment: .leading) {
                            LabeledContent(row.category, value: row.amount.formatted())
                            Text(row.day.formatted(date: .abbreviated, time: .omitted))
                        }
                    }
                }
            }
        }
        .pageIdentity("HealthXMLImport").navigationTitle("Health import")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.xml]) { result in
            pending = []
            message = ""
            loading = true
            Task { @MainActor in
                defer { loading = false }
                do {
                    let url = try result.get()
                    let preview = try await Task.detached(priority: .userInitiated) { try HealthXMLReader.read(url) }.value
                    pending = try fresh(preview.rows, in: context)
                    message = "\(preview.skipped) unsupported or invalid samples, \(preview.duplicates) repeated samples, \(preview.rows.count - pending.count) existing daily totals skipped."
                } catch { message = error.localizedDescription }
            }
        }
        .confirmationDialog("Save up to \(pending.count) daily totals to this device?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Import into Daily log") { save() }
        }
    }

    private func fresh(_ rows: [HealthDay], in db: ModelContext) throws -> [HealthDay] {
        var ids = Set<String>()
        for entry in try db.fetch(FetchDescriptor<DailyRecord>()) {
            if let source = entry.sourceID { ids.insert(source) }
            ids.insert("apple-health:\(DailyHabit.key(entry.created)):\(entry.category)")
        }
        return rows.filter { ids.insert($0.id).inserted }
    }

    private func save() {
        let db = ModelContext(context.container)
        db.autosaveEnabled = false
        do {
            let items = try fresh(pending, in: db)
            for row in items {
                let entry = DailyRecord(row.category, "Apple Health daily total", row.amount)
                entry.created = row.day
                entry.sourceID = row.id
                db.insert(entry)
            }
            try db.save()
            pending = []
            message = "Saved \(items.count) daily totals."
        } catch { db.rollback(); message = error.localizedDescription }
    }
}
