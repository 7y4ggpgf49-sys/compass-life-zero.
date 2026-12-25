import Foundation
import CryptoKit
import CommonCrypto
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import CommonCrypto
import Security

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

enum CompassEncryptedArchiveService {
    private struct Envelope: Codable {
        let formatVersion: Int
        let salt: String
        let sealedData: String
    }

    enum BackupError: Error {
        case invalidPassphrase
        case invalidEnvelope
        case keyDerivationFailed
        case archiveTooLarge
    }

    static func encrypt(_ clear: Data, passphrase: String) throws -> Data {
        guard passphrase.count >= 10, passphrase.count <= 1024 else {
            throw BackupError.invalidPassphrase
        }
        guard clear.count <= 5_000_000 else { throw BackupError.archiveTooLarge }
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        let key = try deriveKey(passphrase: passphrase, salt: salt)
        let sealed = try AES.GCM.seal(clear, using: SymmetricKey(data: key))
        guard let combined = sealed.combined else { throw BackupError.invalidEnvelope }
        let envelope = Envelope(formatVersion: 1, salt: salt.base64EncodedString(),
                                sealedData: combined.base64EncodedString())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(envelope)
        guard data.count <= 6_000_000 else { throw BackupError.archiveTooLarge }
        return data
    }

    static func decrypt(_ encrypted: Data, passphrase: String) throws -> Data {
        guard passphrase.count >= 10, passphrase.count <= 1024 else {
            throw BackupError.invalidPassphrase
        }
        guard encrypted.count <= 6_000_000,
              let envelope = try? JSONDecoder().decode(Envelope.self, from: encrypted),
              envelope.formatVersion == 1,
              let salt = Data(base64Encoded: envelope.salt),
              salt.count == 16,
              let combined = Data(base64Encoded: envelope.sealedData),
              combined.count >= 28, combined.count <= 5_000_100 else {
            throw BackupError.invalidEnvelope
        }
        let key = try deriveKey(passphrase: passphrase, salt: salt)
        let box = try AES.GCM.SealedBox(combined: combined)
        let clear = try AES.GCM.open(box, using: SymmetricKey(data: key))
        guard clear.count <= 5_000_000 else { throw BackupError.archiveTooLarge }
        return clear
    }

    private static func deriveKey(passphrase: String, salt: Data) throws -> Data {
        var output = Data(count: kCCKeySizeAES256)
        let status = output.withUnsafeMutableBytes { outputBytes in
            passphrase.withCString { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes,
                        passphrase.utf8.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress!,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        600_000,
                        outputBytes.bindMemory(to: UInt8.self).baseAddress!,
                        output.count
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw BackupError.keyDerivationFailed }
        return output
    }
}

enum CompassEncryptedBackup {
    private struct Envelope: Codable {
        let format: String
        let version: Int
        let salt: String
        let nonce: String
        let ciphertext: String
    }
    private static let rounds: UInt32 = 310_000
    private static let maximumPlaintext = 5_000_000
    private static let maximumEnvelope = 7_000_000

    static func seal(_ plaintext: Data, passphrase: String) throws -> Data {
        guard plaintext.count <= maximumPlaintext,
              passphrase.count >= 12, passphrase.count <= 1024 else {
            throw BackupError.invalidInput
        }
        var salt = Data(count: 16)
        var nonceBytes = Data(count: 12)
        guard salt.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }) == errSecSuccess,
              nonceBytes.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 12, $0.baseAddress!) }) == errSecSuccess else {
            throw BackupError.cryptoFailure
        }
        let keyData = try deriveKey(passphrase: passphrase, salt: salt)
        let nonce = try AES.GCM.Nonce(data: nonceBytes)
        let box = try AES.GCM.seal(plaintext, using: SymmetricKey(data: keyData), nonce: nonce)
        let envelope = Envelope(format: "CompassEncryptedBackup", version: 1,
                                salt: salt.base64EncodedString(),
                                nonce: nonceBytes.base64EncodedString(),
                                ciphertext: box.combined!.base64EncodedString())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(envelope)
        guard data.count <= maximumEnvelope else { throw BackupError.invalidInput }
        return data
    }

    static func open(_ data: Data, passphrase: String) throws -> Data {
        guard data.count <= maximumEnvelope, passphrase.count >= 12, passphrase.count <= 1024 else {
            throw BackupError.invalidInput
        }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard envelope.format == "CompassEncryptedBackup", envelope.version == 1,
              let salt = Data(base64Encoded: envelope.salt), salt.count == 16,
              let nonceBytes = Data(base64Encoded: envelope.nonce), nonceBytes.count == 12,
              let combined = Data(base64Encoded: envelope.ciphertext),
              combined.count >= 16, combined.count <= maximumPlaintext + 16 else {
            throw BackupError.invalidInput
        }
        let keyData = try deriveKey(passphrase: passphrase, salt: salt)
        let nonce = try AES.GCM.Nonce(data: nonceBytes)
        let box = try AES.GCM.SealedBox(combined: combined)
        let clear = try AES.GCM.open(box, using: SymmetricKey(data: keyData))
        guard clear.count <= maximumPlaintext else { throw BackupError.invalidInput }
        return clear
    }

    private static func deriveKey(passphrase: String, salt: Data) throws -> Data {
        let password = Array(passphrase.utf8)
        var derived = Data(count: 32)
        let status = derived.withUnsafeMutableBytes { output in
            salt.withUnsafeBytes { saltBuffer in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                    String(kCCPRFHmacAlgSHA256), password, password.count,
                    saltBuffer.bindMemory(to: UInt8.self).baseAddress!, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds,
                    output.bindMemory(to: UInt8.self).baseAddress!, 32)
            }
        }
        guard status == kCCSuccess else { throw BackupError.cryptoFailure }
        return derived
    }

    enum BackupError: Error { case invalidInput, cryptoFailure }
}

enum CompassArchiveService {
    private static let maximumArchiveBytes = 5_000_000
    private static let maximumRecords = 5_000

    static func export(_ entries: [CompassEntry]) throws -> Data {
        guard entries.count <= maximumRecords else { throw ArchiveError.tooManyRecords }
        let payload = CompassArchivePayload(
            formatVersion: 1,
            exportedAt: .now,
            records: entries.map(CompassArchiveRecord.init)
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let payloadData = try encoder.encode(payload)
        let digest = SHA256.hash(data: payloadData).map { String(format: "%02x", $0) }.joined()
        let archive = CompassArchive(
            formatVersion: payload.formatVersion,
            exportedAt: payload.exportedAt,
            records: payload.records,
            integritySHA256: digest
        )
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(archive)
        guard data.count <= maximumArchiveBytes else { throw ArchiveError.archiveTooLarge }
        return data
    }

    static func importArchive(_ data: Data, into context: ModelContext) throws -> (inserted: Int, updated: Int, skipped: Int) {
        guard data.count <= maximumArchiveBytes else { throw ArchiveError.archiveTooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(CompassArchive.self, from: data)
        guard archive.formatVersion == 1 else { throw ArchiveError.unsupportedVersion }
        guard archive.records.count <= maximumRecords else { throw ArchiveError.tooManyRecords }
        if let expectedDigest = archive.integritySHA256 {
            let payload = CompassArchivePayload(
                formatVersion: archive.formatVersion,
                exportedAt: archive.exportedAt,
                records: archive.records
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.sortedKeys]
            let payloadData = try encoder.encode(payload)
            let actualDigest = SHA256.hash(data: payloadData).map { String(format: "%02x", $0) }.joined()
            guard expectedDigest.count == 64,
                  expectedDigest == actualDigest else {
                throw ArchiveError.integrityCheckFailed
            }
        }

        let existing = try context.fetch(FetchDescriptor<CompassEntry>())
        let byID = existing.reduce(into: [UUID: CompassEntry]()) { result, entry in
            if result[entry.id] == nil { result[entry.id] = entry }
        }
        var seen = Set<UUID>()
        var inserted = 0
        var updated = 0
        var skipped = 0

        try context.transaction {
            for record in archive.records {
                let createdTime = record.createdAt.timeIntervalSince1970
                let updatedTime = record.updatedAt.timeIntervalSince1970
                guard seen.insert(record.id).inserted,
                      !record.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      record.title.count <= 200,
                      record.details.count <= 10_000,
                      record.category.count <= 120,
                      CompassModuleCatalog.all.contains(where: { $0.id == record.moduleID }),
                      record.amount == nil || record.amount?.isFinite == true,
                      createdTime.isFinite, updatedTime.isFinite,
                      abs(createdTime) <= 8_000_000_000_000,
                      abs(updatedTime) <= 8_000_000_000_000,
                      record.updatedAt >= record.createdAt else {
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
            }
        return (inserted, updated, skipped)
    }

    enum ArchiveError: Error {
        case unsupportedVersion
        case archiveTooLarge
        case tooManyRecords
        case integrityCheckFailed
    }
}

struct CompassPendingReminder: Identifiable {
    let id: String
    let title: String
    let nextDate: Date?
    let repeats: Bool
}

@MainActor
final class CompassReminderService: ObservableObject {
    @Published private(set) var status = "No reminder scheduled."
    @Published private(set) var pendingCount = 0
    @Published private(set) var reminders: [CompassPendingReminder] = []

    func refresh() async {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix("compass.local.") }
        reminders = requests.map { request in
            let trigger = request.trigger as? UNCalendarNotificationTrigger
            return CompassPendingReminder(
                id: request.identifier,
                title: String(request.content.body.prefix(180)),
                nextDate: trigger?.nextTriggerDate(),
                repeats: trigger?.repeats ?? false
            )
        }.sorted {
            ($0.nextDate ?? .distantFuture) < ($1.nextDate ?? .distantFuture)
        }
        pendingCount = reminders.count
    }

    func schedule(title: String, at date: Date, repeatMode: String) async {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard date > .now, !cleanTitle.isEmpty, cleanTitle.count <= 180 else {
            status = "Enter a title under 180 characters and choose a future time."
            return
        }
        do {
            let center = UNUserNotificationCenter.current()
            let allowed = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            guard allowed else { status = "Notifications are disabled in iOS Settings."; return }
            let content = UNMutableNotificationContent()
            content.title = "Compass reminder"
            content.body = cleanTitle
            content.sound = .default
            var components: DateComponents
            let repeats = repeatMode != "Never"
            switch repeatMode {
            case "Daily":
                components = Calendar.current.dateComponents([.hour, .minute], from: date)
            case "Weekly":
                components = Calendar.current.dateComponents([.weekday, .hour, .minute], from: date)
            case "Monthly":
                components = Calendar.current.dateComponents([.day, .hour, .minute], from: date)
            default:
                components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            }
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
            let request = UNNotificationRequest(identifier: "compass.local." + UUID().uuidString, content: content, trigger: trigger)
            try await center.add(request)
            status = "Reminder scheduled for \(date.formatted(date: .abbreviated, time: .shortened))."
            await refresh()
        } catch {
            status = "iOS could not schedule this reminder."
        }
    }

    func cancel(_ identifier: String) async {
        guard identifier.hasPrefix("compass.local.") else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
        status = "Reminder cancelled."
        await refresh()
    }

    func cancelAll() async {
        let ids = reminders.map(\.id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        status = "Compass reminders cleared."
        await refresh()
    }
}

struct CompassReminderView: View {
    @StateObject private var service = CompassReminderService()
    @State private var title = ""
    @State private var date = Date().addingTimeInterval(3600)
    @State private var repeatMode = "Never"

    var body: some View {
        Form {
            Section("New reminder") {
                TextField("Reminder title", text: $title)
                DatePicker("Date and time", selection: $date, in: Date()...)
                Picker("Repeat", selection: $repeatMode) {
                    ForEach(["Never", "Daily", "Weekly", "Monthly"], id: \.self) { Text($0) }
                }
                Button("Schedule reminder") {
                    Task {
                        await service.schedule(title: title, at: date, repeatMode: repeatMode)
                        if service.status.hasPrefix("Reminder scheduled") { title = "" }
                    }
                }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Section("Pending reminders") {
                Text("\(service.pendingCount) pending Compass reminders")
                    .font(.caption).foregroundStyle(.secondary)
                if service.reminders.isEmpty {
                    ContentUnavailableView("No pending reminders", systemImage: "bell.slash",
                        description: Text("Schedule a reminder above to see it here."))
                } else {
                    ForEach(service.reminders) { reminder in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(reminder.title).font(.headline)
                            Text(reminder.nextDate?.formatted(date: .abbreviated, time: .shortened) ?? "Next delivery unavailable")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(reminder.repeats ? "Repeats" : "One time")
                                .font(.caption2).foregroundStyle(.tertiary)
                            Button("Cancel this reminder", role: .destructive) {
                                Task { await service.cancel(reminder.id) }
                            }
                            .font(.caption)
                        }
                    }
                }
            }
            Section("Status") {
                Text(service.status)
                Button("Clear all Compass reminders", role: .destructive) {
                    Task { await service.cancelAll() }
                }
                .disabled(service.reminders.isEmpty)
            }
            Section {
                Text("One-time and repeating reminders are scheduled by iOS on this device. Daily, weekly and monthly repeats use the selected local time. Delivery depends on notification permission and iOS settings. They do not run remote agents or synchronize to the web app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Reminders")
        .task { await service.refresh() }
    }
}


struct CompassDataToolsView: View {
    @Query(sort: \CompassEntry.updatedAt, order: .reverse) private var entries: [CompassEntry]
    @Environment(\.modelContext) private var modelContext
    @State private var exporting = false
    @State private var importing = false
    @State private var legacyImporting = false
    @State private var encryptedImporting = false
    @State private var legacyPassword = ""
    @State private var backupPassphrase = ""
    @State private var encryptedBackupPassphrase = ""
    @State private var encryptedExporting = false
    @State private var encryptedImporting = false
    @State private var encryptedDocument = CompassArchiveDocument()
    @State private var document = CompassArchiveDocument()
    @State private var status = "Your records stay on this iPhone unless you export them."
    @State private var showingReminder = false

    var body: some View {
        List {
            Section("Local data") {
                LabeledContent("Saved records", value: String(entries.count))
                LabeledContent("Storage", value: "On this iPhone")
                Button {
                    do {
                        document = CompassArchiveDocument(data: try CompassArchiveService.export(entries))
                        exporting = true
                    } catch {
                        status = "Compass could not prepare the archive."
                    }
                } label: {
                    Label("Export Compass records", systemImage: "square.and.arrow.up")
                }
                Button {
                    importing = true
                } label: {
                    Label("Import and merge native archive", systemImage: "square.and.arrow.down")
                }
                SecureField("Backup passphrase, 12+ characters", text: $backupPassphrase)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    do {
                        let plain = try CompassArchiveService.export(entries)
                        document = CompassArchiveDocument(data: try CompassEncryptedBackup.seal(plain, passphrase: backupPassphrase))
                        exporting = true
                        status = "Encrypted backup prepared. Keep the passphrase separate. Compass cannot recover it."
                    } catch {
                        status = "Encrypted backup could not be prepared. Use a passphrase of at least 12 characters."
                    }
                } label: {
                    Label("Export encrypted backup", systemImage: "lock.doc")
                }
                .disabled(backupPassphrase.count < 12)
                Button { encryptedImporting = true } label: {
                    Label("Import encrypted backup", systemImage: "lock.open")
                }
                .disabled(backupPassphrase.count < 12)
                SecureField("Old Compass vault passphrase", text: $legacyPassword)
                SecureField("Encrypted backup passphrase, 10+ characters", text: $encryptedBackupPassphrase)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    do {
                        let archive = try CompassArchiveService.export(entries)
                        encryptedDocument = CompassArchiveDocument(data: try CompassEncryptedArchiveService.encrypt(archive, passphrase: encryptedBackupPassphrase))
                        encryptedExporting = true
                    } catch {
                        status = "Encrypted backup could not be prepared. Check the passphrase and archive size."
                    }
                } label: {
                    Label("Export encrypted backup", systemImage: "lock.doc")
                }
                .disabled(encryptedBackupPassphrase.count < 10)
                Button { encryptedImporting = true } label: {
                    Label("Restore encrypted backup", systemImage: "lock.open")
                }
                .disabled(encryptedBackupPassphrase.count < 10)
                Button {
                    legacyImporting = true
                } label: {
                    Label("Import old encrypted web backup", systemImage: "lock.doc")
                }
                .disabled(legacyPassword.isEmpty)
                NavigationLink {
                    CompassReminderView()
                } label: {
                    Label("Local reminders", systemImage: "bell.badge")
                }
            }
            Section("Import behavior") {
                Text("Plain JSON archives use a SHA-256 integrity digest, which detects accidental changes but does not provide confidentiality or authenticity. Use the encrypted backup actions for private exports. Encrypted backups use PBKDF2-HMAC-SHA256 with a random salt and AES-GCM authentication. Choose a unique passphrase of at least 12 characters and store it separately. Compass cannot recover a lost passphrase.")
                Text("The legacy importer accepts the encrypted JSON backup exported by the old Compass web app. It decrypts locally with your old passphrase and imports supported tasks, goals, bills, logs, chat and settings. It does not import provider credentials or claim full compatibility with every web module.")
                    .foregroundStyle(.secondary)
            }
            Section("Status") {
                Text(status)
                    .font(.footnote)
            }
        }
        .navigationTitle("Data & device tools")
        .fileExporter(
            isPresented: $encryptedExporting,
            document: encryptedDocument,
            contentType: .json,
            defaultFilename: "Compass-encrypted-backup"
        ) { result in
            status = result.map { _ in "Encrypted backup exported. Keep the passphrase separate. Compass does not store it." }
                .mapError { _ in "Encrypted backup export failed or was cancelled." }
                .fold(success: { $0 }, failure: { $0 })
        }
        .fileExporter(
            isPresented: $exporting,
            document: document,
            contentType: .json,
            defaultFilename: "Compass-archive"
        ) { result in
            switch result {
            case .success:
                status = "Archive exported. If encrypted, keep its passphrase separate from the file."
                backupPassphrase = ""
            case .failure: status = "Export was cancelled or failed."
            }
        }
        .fileImporter(
            isPresented: $encryptedImporting,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let encrypted = try Data(contentsOf: url, options: [.mappedIfSafe])
                let clear = try CompassEncryptedArchiveService.decrypt(encrypted, passphrase: encryptedBackupPassphrase)
                let outcome = try CompassArchiveService.importArchive(clear, into: modelContext)
                encryptedBackupPassphrase = ""
                status = "Encrypted restore complete. Added \(outcome.inserted), updated \(outcome.updated), skipped \(outcome.skipped)."
            } catch {
                status = "Encrypted restore failed. Check the backup and passphrase. Existing records were not intentionally overwritten by an invalid archive."
            }
        }
        .fileImporter(
            isPresented: $encryptedImporting,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let encrypted = try Data(contentsOf: url)
                let clear = try CompassEncryptedBackup.open(encrypted, passphrase: backupPassphrase)
                let outcome = try CompassArchiveService.importArchive(clear, into: modelContext)
                backupPassphrase = ""
                status = "Encrypted backup restored. Added \(outcome.inserted), updated \(outcome.updated), skipped \(outcome.skipped)."
            } catch {
                status = "Encrypted backup could not be opened. Check the file and passphrase. No records were imported."
            }
        }
        .fileImporter(
            isPresented: $legacyImporting,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let outcome = try CompassLegacyVaultImporter.importBackup(data, passphrase: legacyPassword, into: modelContext)
                legacyPassword = ""
                status = "Legacy migration complete. Added \(outcome.inserted), skipped \(outcome.skipped). Tasks: \(outcome.tasks), goals: \(outcome.goals), bills: \(outcome.bills), logs: \(outcome.logs), chat messages: \(outcome.chat). Unsupported sections not imported: \(outcome.unsupportedSections.isEmpty ? "none" : outcome.unsupportedSections.joined(separator: ", "))."
            } catch {
                status = "Legacy import failed. Check the old passphrase and encrypted backup. No web app connection was used."
            }
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let outcome = try CompassArchiveService.importArchive(data, into: modelContext)
                status = "Import complete. Added \(outcome.inserted), updated \(outcome.updated), skipped \(outcome.skipped)."
            } catch {
                status = "Import failed. The archive was not accepted."
            }
        }
    }
}
