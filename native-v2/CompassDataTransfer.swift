import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct CompassArchiveRecord: Codable, Identifiable {
    var id: UUID
    var moduleID: String
    var title: String
    var details: String
    var createdAt: Date
    var updatedAt: Date
    var isComplete: Bool
    var amount: Double?
    var category: String

    init(_ entry: CompassEntry) {
        id = entry.id
        moduleID = entry.moduleID
        title = entry.title
        details = entry.details
        createdAt = entry.createdAt
        updatedAt = entry.updatedAt
        isComplete = entry.isComplete
        amount = entry.amount
        category = entry.category
    }

    func makeEntry() -> CompassEntry {
        let entry = CompassEntry(moduleID: moduleID, title: title, details: details, category: category, amount: amount)
        entry.id = id
        entry.createdAt = createdAt
        entry.updatedAt = updatedAt
        entry.isComplete = isComplete
        return entry
    }
}

struct CompassArchive: Codable {
    var formatVersion: Int
    var exportedAt: Date
    var records: [CompassArchiveRecord]
}

struct CompassArchiveDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data = Data()) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum CompassArchiveService {
    static func export(_ entries: [CompassEntry]) throws -> Data {
        let archive = CompassArchive(
            formatVersion: 1,
            exportedAt: .now,
            records: entries.map(CompassArchiveRecord.init)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(archive)
    }

    static func importArchive(_ data: Data, into context: ModelContext) throws -> (inserted: Int, updated: Int, skipped: Int) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(CompassArchive.self, from: data)
        guard archive.formatVersion == 1 else {
            throw ArchiveError.unsupportedVersion
        }
        let existing = try context.fetch(FetchDescriptor<CompassEntry>())
        let byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.id, $0) })
        var inserted = 0
        var updated = 0
        var skipped = 0

        for record in archive.records {
            guard !record.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  CompassModuleCatalog.all.contains(where: { $0.id == record.moduleID }),
                  record.amount == nil || record.amount?.isFinite == true else {
                skipped += 1
                continue
            }
            if let current = byID[record.id] {
                guard record.updatedAt > current.updatedAt else {
                    skipped += 1
                    continue
                }
                current.moduleID = record.moduleID
                current.title = record.title
                current.details = record.details
                current.category = record.category
                current.amount = record.amount
                current.createdAt = record.createdAt
                current.updatedAt = record.updatedAt
                current.isComplete = record.isComplete
                updated += 1
            } else {
                context.insert(record.makeEntry())
                inserted += 1
            }
        }
        try context.save()
        return (inserted, updated, skipped)
    }

    enum ArchiveError: Error {
        case unsupportedVersion
    }
}

@MainActor
final class CompassReminderService: ObservableObject {
    @Published private(set) var status = "No reminder scheduled."
    @Published private(set) var pendingCount = 0

    func refresh() async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        pendingCount = requests.filter { $0.identifier.hasPrefix("compass.local.") }.count
    }

    func schedule(title: String, at date: Date) async {
        guard date > .now else { status = "Choose a future time."; return }
        do {
            let center = UNUserNotificationCenter.current()
            let allowed = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard allowed else { status = "Notifications are disabled in iOS Settings."; return }
            let content = UNMutableNotificationContent()
            content.title = "Compass reminder"
            content.body = String(title.prefix(180))
            content.sound = .default
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: "compass.local." + UUID().uuidString, content: content, trigger: trigger)
            try await center.add(request)
            status = "Reminder scheduled for \(date.formatted(date: .abbreviated, time: .shortened))."
            await refresh()
        } catch {
            status = "iOS could not schedule this reminder."
        }
    }

    func cancelAll() async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix("compass.local.") }
            .map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        status = "Compass reminders cleared."
        await refresh()
    }
}

struct CompassReminderView: View {
    @StateObject private var service = CompassReminderService()
    @State private var title = ""
    @State private var date = Date().addingTimeInterval(3600)

    var body: some View {
        Form {
            Section("New reminder") {
                TextField("Reminder title", text: $title)
                DatePicker("Date and time", selection: $date, in: Date()...)
                Button("Schedule reminder") {
                    Task { await service.schedule(title: title.trimmingCharacters(in: .whitespacesAndNewlines), at: date) }
                }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Section("Status") {
                Text(service.status)
                Text("\(service.pendingCount) pending Compass reminders")
                    .foregroundStyle(.secondary)
                Button("Clear Compass reminders", role: .destructive) {
                    Task { await service.cancelAll() }
                }
            }
            Section {
                Text("Reminders are stored by iOS on this device. Delivery depends on notification permission and iOS settings. They do not run remote agents or synchronize to the web app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Reminders")
        .task { await service.refresh() }
    }
}
