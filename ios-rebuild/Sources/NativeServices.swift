import Foundation
import Combine
import CryptoKit
import SwiftData
import SwiftUI
import Security
import EventKit
import UserNotifications
import HealthKit
import Speech
import AVFoundation
import WatchConnectivity
import WidgetKit

enum CompassKeychain {
    private static let service = "com.compasslifezero.native"
    private static let account = "backend-owner-token"

    static func save(_ value: String) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let item = query.merging(attributes) { _, value in value }
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func remove() throws {
        let status = SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ] as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
    }

    static func saveRecoveryKey(_ value: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "native-vault-recovery-key"
        ]
        SecItemDelete(query as CFDictionary)
        var insert = query
        insert[kSecValueData as String] = Data(value.utf8)
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func readRecoveryKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "native-vault-recovery-key",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

struct CompassBackendStatus: Decodable {
    var chat: Bool?
    var voice: Bool?
    var cloud: Bool?
    var calendar: Bool?
    var bank: Bool?
    var credit: Bool?
    var push: Bool?
    var chatProvider: String?
    var freeBackup: Bool?
    var research: Bool?
}

struct CompassChatReply: Decodable {
    var answer: String
    var sources: [CompassSource]?
}

struct CompassSource: Decodable, Identifiable {
    var title: String
    var url: URL
    var id: String { url.absoluteString }
}

struct CompassAccount: Decodable, Identifiable {
    var name: String
    var mask: String?
    var currency: String?
    var current: Double?
    var available: Double?
    var type: String?
    var id: String { name + (mask ?? "") }
}

struct CompassBankBalances: Decodable {
    var accounts: [CompassAccount]
    var readAt: String?
}

struct CompassTransaction: Decodable, Identifiable {
    var id: String
    var date: String
    var amount: Double
    var name: String
    var currency: String?
    var pending: Bool?
}

struct CompassBankRecords: Decodable {
    var transactions: [CompassTransaction]
}

struct CompassCreditRecord: Decodable, Identifiable {
    var date: String
    var score: Int
    var source: String
    var model: String
    var id: String { date + source + model }
}

struct CompassCreditResponse: Decodable {
    var records: [CompassCreditRecord]
}

// Retain POST bodies and bearer credentials at the configured origin only.
private final class BackendRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class CompassBackend: ObservableObject {
    @Published private(set) var baseURL = UserDefaults.standard.string(forKey: "compass.backend.url") ?? ""
    @Published private(set) var status: CompassBackendStatus?
    @Published private(set) var connectionMessage = "Backend not connected"
    @Published private(set) var financeMessage = ""
    @Published private(set) var accounts: [CompassAccount] = []
    @Published private(set) var transactions: [CompassTransaction] = []
    @Published private(set) var creditRecords: [CompassCreditRecord] = []
    @Published private(set) var busy = false

    @Published private(set) var chatModels: [String] = []
    @Published private(set) var modelMessage = ""
    @Published var selectedModel = ""
    @Published var useFreeBackup = false
    private var connectionID = UUID()
    private static let transport = URLSession(configuration: .ephemeral, delegate: BackendRedirectPolicy(), delegateQueue: nil)

    private func resetConnection() {
        connectionID = UUID()
        chatModels = []
        selectedModel = ""
        useFreeBackup = false
        modelMessage = ""
        status = nil
        financeMessage = ""
        accounts = []
        transactions = []
        creditRecords = []
    }

    var isConfigured: Bool { URL(string: baseURL)?.scheme == "https" && CompassKeychain.read() != nil }

    func configure(url: String, token: String) throws {
        guard let parsed = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
              parsed.scheme == "https", parsed.host != nil, parsed.user == nil, parsed.password == nil,
              parsed.path.isEmpty || parsed.path == "/", parsed.query == nil, parsed.fragment == nil else {
            throw NSError(domain: "Compass", code: 1, userInfo: [NSLocalizedDescriptionKey: "Enter the HTTPS backend origin only."])
        }
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanToken.count >= 40, !cleanToken.contains(" ") else {
            throw NSError(domain: "Compass", code: 2, userInfo: [NSLocalizedDescriptionKey: "The owner token must be at least 40 characters."])
        }
        try CompassKeychain.save(cleanToken)
        resetConnection()
        connectionMessage = "Saved. Test connection to check available services."
        baseURL = parsed.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        UserDefaults.standard.set(baseURL, forKey: "compass.backend.url")
    }

    func disconnect() {
        do { try CompassKeychain.remove() }
        catch {
            connectionMessage = "Could not remove the Keychain token. Unlock the device and retry."
            return
        }
        resetConnection()
        baseURL = ""
        UserDefaults.standard.removeObject(forKey: "compass.backend.url")
        connectionMessage = "Backend disconnected"
    }

    private func makeRequest(_ path: String, body: [String: Any]) throws -> URLRequest {
        guard isConfigured, let root = URL(string: baseURL), let token = CompassKeychain.read() else {
            throw NSError(domain: "Compass", code: 3, userInfo: [NSLocalizedDescriptionKey: "Connect your private backend in Settings first."])
        }
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let url = root.appending(path: cleanPath)
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    func post<T: Decodable>(_ path: String, body: [String: Any] = [:]) async throws -> T {
        let request = try makeRequest(path, body: body)
        let id = connectionID
        let (data, response) = try await Self.transport.data(for: request)
        try Task.checkCancellation()
        guard id == connectionID else { throw CancellationError() }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "CompassBackend", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message ?? "Backend request failed (\(http.statusCode))."])
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func refreshStatus() async {
        guard isConfigured else { connectionMessage = "Backend not connected"; return }
        let id = connectionID
        do {
            let result: CompassBackendStatus = try await post("/status")
            guard result.chat != nil else { throw URLError(.badServerResponse) }
            status = result
            if result.freeBackup != true { useFreeBackup = false }
            if result.chatProvider != "Groq" { selectedModel = ""; chatModels = [] }
            connectionMessage = result.chat == true
                ? "Connected • Chat configured: " + (result.chatProvider ?? "server default")
                : "Connected • Primary chat disabled on the server."
        } catch {
            guard id == connectionID else { return }
            status = nil
            useFreeBackup = false
            connectionMessage = error.localizedDescription
        }
    }

    func discoverModels() async {
        struct Catalog: Decodable { let models: [String] }
        let id = connectionID
        modelMessage = "Checking Groq…"
        do {
            let catalog: Catalog = try await post("/chat/models")
            chatModels = catalog.models
            if !chatModels.contains(selectedModel) { selectedModel = "" }
            modelMessage = chatModels.isEmpty ? "No supported Groq models were advertised." : "Access depends on your Groq account."
        } catch {
            guard id == connectionID else { return }
            modelMessage = error.localizedDescription
        }
    }

    private func streamChat(_ body: [String: Any], partial: (String) -> Void) async throws -> String {
        struct Packet: Decodable {
            let answer, delta, error: String?
            let done: Bool?
        }
        let id = connectionID
        var request = try makeRequest("/chat", body: body)
        request.setValue("application/x-ndjson", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await Self.transport.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let streaming = http.mimeType == "application/x-ndjson"
        var answer = ""
        var lastUpdate = Date.distantPast
        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard id == connectionID else { throw CancellationError() }
            guard line.utf8.count <= 150_000 else { throw URLError(.dataLengthExceedsMaximum) }
            let packet = try? JSONDecoder().decode(Packet.self, from: Data(line.utf8))
            guard (200..<300).contains(http.statusCode) else {
                let detail = packet?.error ?? "Chat failed (HTTP \(http.statusCode))."
                throw NSError(domain: "CompassBackend", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: detail])
            }
            guard let packet else { throw URLError(.cannotParseResponse) }
            if let error = packet.error {
                throw NSError(domain: "CompassStream", code: 1, userInfo: [NSLocalizedDescriptionKey: error])
            }
            if !streaming, let value = packet.answer, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value
            }
            if let chunk = packet.delta, streaming {
                answer += chunk
                guard answer.utf16.count <= 12000 else { throw URLError(.dataLengthExceedsMaximum) }
                if Date().timeIntervalSince(lastUpdate) >= 0.08 {
                    partial(answer)
                    lastUpdate = Date()
                }
            }
            if streaming, packet.done == true, !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return answer
            }
        }
        throw URLError(.networkConnectionLost)
    }

    func ask(_ question: String, history: [[String: String]], allowBackup: Bool = false,
             specialist: String = "General", partial: (String) -> Void = { _ in }) async throws -> String {
        let id = connectionID
        var body: [String: Any] = ["question": question, "history": Array(history.suffix(8))]
        body["specialist"] = specialist
        if status?.chatProvider == "Groq", !selectedModel.isEmpty { body["groqModel"] = selectedModel }
        let backupAllowed = allowBackup && useFreeBackup && status?.freeBackup == true
        do {
            return try await streamChat(body, partial: partial)
        } catch let error as NSError {
            guard id == connectionID, backupAllowed, useFreeBackup, !Task.isCancelled,
                  error.domain == "CompassBackend", [429, 502, 503, 504].contains(error.code)
            else { throw error }
            let reply: CompassChatReply = try await post("/chat/backup", body: [
                "question": question, "confirm": "SEND QUESTION TO FREE BACKUP"
            ])
            guard !reply.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw URLError(.badServerResponse)
            }
            return "OpenRouter free backup (primary HTTP \(error.code))\n" + reply.answer
        }
    }

    func refreshFinance(sync: Bool = false) async {
        guard isConfigured, !busy else { return }
        let id = connectionID
        busy = true
        defer { busy = false }
        financeMessage = "Refreshing…"
        var failures: [String] = []
        do {
            let records: CompassBankRecords = try await post(sync ? "/bank/sync" : "/bank/records")
            transactions = records.transactions
        } catch { transactions = []; failures.append("Transactions: " + error.localizedDescription) }
        guard id == connectionID else { return }
        do {
            let balances: CompassBankBalances = try await post("/bank/balances")
            accounts = balances.accounts
        } catch { accounts = []; failures.append("Balances: " + error.localizedDescription) }
        guard id == connectionID else { return }
        do {
            let credit: CompassCreditResponse = try await post("/credit/records")
            creditRecords = credit.records
        } catch { creditRecords = []; failures.append("Credit: " + error.localizedDescription) }
        guard id == connectionID else { return }
        financeMessage = failures.isEmpty ? "Loaded " + Date.now.formatted() : failures.joined(separator: "\n")
    }
}

@MainActor
final class CompassCalendar: ObservableObject {
    @Published private(set) var events: [EKEvent] = []
    @Published private(set) var message = "Calendar access not requested"
    let store = EKEventStore()

    func events(in range: DateInterval) async throws -> [EKEvent] {
        guard try await store.requestFullAccessToEvents() else {
            events = []
            throw NSError(domain: "Compass", code: 20, userInfo: [NSLocalizedDescriptionKey: "Allow full Calendar access in iPhone Settings."])
        }
        return store.events(matching: store.predicateForEvents(withStart: range.start, end: range.end, calendars: nil))
            .filter { $0.startDate < range.end && $0.endDate > range.start && $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
    }

    struct Reminder: Identifiable {
        let id: String
        let display: String
    }

    private func authorizeReminders() async throws {
        guard try await store.requestFullAccessToReminders() else {
            throw NSError(domain: "Compass", code: 21, userInfo: [NSLocalizedDescriptionKey: "Allow full Reminders access in iPhone Settings."])
        }
    }

    func reminders(in range: DateInterval) async throws -> [Reminder] {
        try await authorizeReminders()
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: range.start, ending: range.end, calendars: nil)
        // Copy values on EventKit's callback queue before returning to the main actor.
        return try await withCheckedThrowingContinuation { continuation in
            store.fetchReminders(matching: predicate) { items in
                guard let items else {
                    continuation.resume(throwing: NSError(domain: "Compass", code: 22, userInfo: [NSLocalizedDescriptionKey: "Could not load reminders."]))
                    return
                }
                let entries: [(Date, Reminder)] = items.compactMap { item in
                    guard let due = item.dueDateComponents, let date = (due.calendar ?? Calendar.current).date(from: due),
                          date >= range.start, date < range.end else { return nil }
                    let time = date.formatted(date: .abbreviated, time: due.hour == nil ? .omitted : .shortened)
                    return (date, Reminder(id: item.calendarItemIdentifier, display: time + " · " + (item.title ?? "Untitled")))
                }
                continuation.resume(returning: entries.sorted { $0.0 < $1.0 }.map { $0.1 })
            }
        }
    }

    func saveReminder(title: String, due: Date) async throws {
        try await authorizeReminders()
        guard due > Date(), let destination = store.defaultCalendarForNewReminders() else {
            throw NSError(domain: "Compass", code: 23, userInfo: [NSLocalizedDescriptionKey: "Choose a future date and a default Reminders list."])
        }
        let item = EKReminder(eventStore: store)
        item.title = title
        item.calendar = destination
        item.dueDateComponents = Calendar.current.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute], from: due)
        item.addAlarm(EKAlarm(absoluteDate: due))
        try store.save(item, commit: true)
    }

    func completeReminder(id: String) async throws {
        try await authorizeReminders()
        guard let item = store.calendarItem(withIdentifier: id) as? EKReminder, !item.isCompleted else {
            throw NSError(domain: "Compass", code: 24, userInfo: [NSLocalizedDescriptionKey: "Reminder changed. Refresh the list."])
        }
        item.isCompleted = true
        do { try store.save(item, commit: true) }
        catch { item.reset(); throw error }
    }

    func add(_ title: String, start: Date, end: Date) async -> Bool {
        do {
            guard start < end, !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
                message = "Enter a title and an end after the start."
                return false
            }
            guard try await store.requestFullAccessToEvents(), let destination = store.defaultCalendarForNewEvents else {
                message = "Allow calendar access and choose a default calendar."
                return false
            }
            let predicate = store.predicateForEvents(withStart:start,end:end,calendars:nil)
            guard !store.events(matching:predicate).contains(where: { !$0.isAllDay && $0.availability != .free && $0.endDate > start && $0.startDate < end }) else {
                message = "A calendar event overlaps this time. Choose another slot."
                return false
            }
            let event = EKEvent(eventStore:store)
            event.title = title
            event.calendar = destination
            event.startDate = start
            event.endDate = end
            try store.save(event,span:.thisEvent)
            await requestAndLoad()
            message = "Saved to " + destination.title
            return true
        } catch { message = error.localizedDescription; return false }
    }

    func requestAndLoad() async {
        do {
            events = []
            let start = Calendar.current.startOfDay(for: .now)
            let end = Calendar.current.date(byAdding: .day, value: 30, to: start) ?? start
            events = try await events(in: DateInterval(start: start, end: end))
            message = "\(events.count) events in the next 30 days"
        } catch {
            message = error.localizedDescription
        }
    }
}

@MainActor
final class CompassNotifications: ObservableObject {
    @Published private(set) var authorized = false
    @Published private(set) var message = "Notifications not enabled"

    func requestPermission() async {
        do {
            authorized = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            message = authorized ? "Notifications enabled" : "Notifications denied"
        } catch {
            message = error.localizedDescription
        }
    }

    func schedule(title: String, at date: Date, frequency: String) async throws {
        guard authorized else { throw NSError(domain: "Compass", code: 10, userInfo: [NSLocalizedDescriptionKey: "Enable notifications first."]) }
        guard frequency != "Once" || date > .now else { throw NSError(domain: "Compass", code: 11, userInfo: [NSLocalizedDescriptionKey: "Choose a future time."]) }
        let content = UNMutableNotificationContent()
        content.title = "Compass"
        content.body = title
        content.sound = .default
        let fields: Set<Calendar.Component> = frequency == "Daily" ? [.hour,.minute] : frequency == "Weekly" ? [.weekday,.hour,.minute] : [.year,.month,.day,.hour,.minute,.second]
        let components = Calendar.current.dateComponents(fields,from:date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components,repeats:frequency != "Once")
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        try await UNUserNotificationCenter.current().add(request)
    }
}

@MainActor
final class CompassHealth: ObservableObject {
    struct Reading: Identifiable {
        let id: String
        let value: String
    }

    @Published private(set) var readings: [Reading] = []
    @Published private(set) var loading = false
    @Published private(set) var message = "Health access not requested"
    private let store = HKHealthStore()

    func requestAndLoad() async {
        guard !loading else { return }
        readings = []
        guard HKHealthStore.isHealthDataAvailable() else { message = "Apple Health is unavailable on this device"; return }
        loading = true
        defer { loading = false }
        let measures: [(HKQuantityTypeIdentifier, String, HKUnit, String)] = [
            (.stepCount, "Steps", .count(), ""),
            (.activeEnergyBurned, "Active energy", .kilocalorie(), " kcal"),
            (.appleExerciseTime, "Exercise", .minute(), " min"),
            (.distanceWalkingRunning, "Walking and running", .meter(), " m"),
            (.dietaryWater, "Water", .literUnit(with: .milli), " mL"),
            (.dietaryEnergyConsumed, "Food energy", .kilocalorie(), " kcal"),
            (.dietaryProtein, "Protein", .gram(), " g"),
            (.heartRate, "Latest heart rate", HKUnit.count().unitDivided(by: .minute()), " bpm"),
            (.bodyMass, "Latest weight", .gramUnit(with: .kilo), " kg")
        ]
        var types: Set<HKObjectType> = [HKObjectType.workoutType()]
        for (identifier, _, _, _) in measures {
            if let type = HKObjectType.quantityType(forIdentifier: identifier) { types.insert(type) }
        }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(sleep) }
        do {
            try await store.requestAuthorization(toShare: [], read: types)
        } catch { message = error.localizedDescription; return }
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
        var failures: [String] = []
        for (identifier, label, unit, suffix) in measures {
            guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { continue }
            do {
                var text = "Unavailable"
                if identifier == .heartRate || identifier == .bodyMass {
                    let filter = HKQuery.predicateForSamples(withStart: nil, end: now, options: .strictEndDate)
                    if let sample = try await samples(type, filter, limit: 1).first as? HKQuantitySample {
                        let number = sample.quantity.doubleValue(for: unit).formatted(.number.precision(.fractionLength(0...1)))
                        text = number + suffix + " · " + sample.endDate.formatted()
                    }
                } else if let value = try await sum(type, predicate, unit) {
                    text = value.formatted(.number.precision(.fractionLength(0...1))) + suffix
                }
                readings.append(Reading(id: label, value: text))
            } catch { failures.append(label) }
        }
        do {
            let workouts = try await samples(HKObjectType.workoutType(), predicate)
            readings.append(Reading(id: "Workouts overlapping today", value: workouts.isEmpty ? "Unavailable" : workouts.count.formatted()))
        } catch { failures.append("Workouts") }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            do {
                let values = try await samples(sleep, predicate).compactMap { $0 as? HKCategorySample }
                let stages: [HKCategoryValueSleepAnalysis] = [.asleepUnspecified, .asleepCore, .asleepDeep, .asleepREM]
                let asleep = stages.map { $0.rawValue }
                // Watch and phone sources may report overlapping periods. Count each minute once.
                var end = start
                var duration: TimeInterval = 0
                for sample in values.reversed() where asleep.contains(sample.value) {
                    let next = min(now, sample.endDate)
                    duration += max(0, next.timeIntervalSince(max(sample.startDate, end)))
                    end = max(end, next)
                }
                readings.append(Reading(id: "Sleep since midnight", value: duration > 0 ? "\(Int(duration / 60)) min" : "Unavailable"))
            } catch { failures.append("Sleep") }
        }
        message = failures.isEmpty ? "Updated " + now.formatted() : "Could not read " + failures.joined(separator: ", ")
    }

    private func samples(_ type: HKSampleType, _ predicate: NSPredicate, limit: Int = HKObjectQueryNoLimit) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: limit, sortDescriptors: [sort]) { _, items, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: items ?? []) }
            }
            store.execute(query)
        }
    }

    private func sum(_ type: HKQuantityType, _ predicate: NSPredicate, _ unit: HKUnit) async throws -> Double? {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, result, error in
                if let error { continuation.resume(throwing: error); return }
                continuation.resume(returning: result?.sumQuantity()?.doubleValue(for: unit))
            }
            store.execute(query)
        }
    }
}

@MainActor
final class CompassWatchBridge: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var isReachable = false
    @Published private(set) var lastMessage = "Apple Watch not connected"

    override init() {
        super.init()
        #if PERSONAL_BUILD
        return
        #else
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        #endif
    }

    #if !PERSONAL_BUILD
    // Only opaque identifiers persist in defaults. Titles travel in the user's selected Watch snapshot.
    @Published private(set) var requests = UserDefaults.standard.stringArray(forKey: "watch.requests") ?? []
    private var grants = UserDefaults.standard.dictionary(forKey: "watch.grants") as? [String: String] ?? [:]
    private var outgoing: [[String: String]]?

    func share(_ tasks: [CompassTask], goals: Int) {
        let open = tasks.filter { !$0.isComplete }.sorted { $0.dueDate < $1.dueDate }
        outgoing = open.prefix(10).map { task in
            ["id": task.id.uuidString, "key": UUID().uuidString, "title": String(task.title.prefix(80))]
        }
        grants = [:]
        for item in outgoing ?? [] {
            if let key = item["key"], let id = item["id"] { grants[key] = id }
        }
        requests = []
        persistWatchAccess()
        sendSummary(openTasks: open.count, goals: goals)
    }

    func resolve(_ key: String, openTasks: Int, goals: Int) {
        grants.removeValue(forKey: key)
        requests.removeAll { $0 == key }
        persistWatchAccess()
        sendSummary(openTasks: openTasks, goals: goals)
    }

    func revoke(openTasks: Int, goals: Int) {
        grants = [:]
        requests = []
        outgoing = []
        persistWatchAccess()
        sendSummary(openTasks: openTasks, goals: goals)
    }

    private func persistWatchAccess() {
        UserDefaults.standard.set(grants, forKey: "watch.grants")
        UserDefaults.standard.set(requests, forKey: "watch.requests")
    }

    func taskID(for key: String) -> UUID? {
        grants[key].flatMap { UUID(uuidString: $0) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let key = userInfo["completeTask"] as? String, UUID(uuidString: key) != nil else { return }
        Task { @MainActor [weak self] in
            guard let self, self.grants[key] != nil, !self.requests.contains(key) else { return }
            self.requests.append(key)
            self.persistWatchAccess()
            self.lastMessage = "Review the Watch request before completing this task."
        }
    }
    #endif

    private var pending: (tasks: Int, goals: Int)?

    func sendSummary(openTasks: Int, goals: Int) {
        #if !PERSONAL_BUILD
        guard WCSession.isSupported() else { lastMessage = "Watch connectivity unavailable"; return }
        pending = (openTasks, goals)
        flush()
        #endif
    }

    private func flush() {
        guard let pending else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { lastMessage = "Waiting for activation"; return }
        guard session.isPaired, session.isWatchAppInstalled else {
            lastMessage = "Pair your Watch and install Compass to sync."
            return
        }
        do {
            // A summary is a snapshot. Replace obsolete pending totals while the Watch is offline.
            var packet: [String: Any] = ["openTasks": pending.tasks, "goals": pending.goals,
                                         "updatedAt": Date().timeIntervalSince1970]
            #if !PERSONAL_BUILD
            let previous = session.applicationContext["offers"] as? [[String: String]] ?? []
            packet["offers"] = (outgoing ?? previous).filter { grants[$0["key"] ?? ""] != nil }
                .map { ["key": $0["key"] ?? "", "title": $0["title"] ?? ""] }
            #endif
            try session.updateApplicationContext(packet)
            #if !PERSONAL_BUILD
            outgoing = nil
            #endif
            self.pending = nil
            lastMessage = "Latest summary queued for Apple Watch"
        } catch { lastMessage = error.localizedDescription }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.flush() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let stamp = applicationContext["receivedAt"] as? Double else { return }
        Task { @MainActor [weak self] in
            guard WCSession.default.applicationContext["updatedAt"] as? Double == stamp else { return }
            self?.lastMessage = "Watch received summary from " + Date(timeIntervalSince1970: stamp).formatted()
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor [weak self] in
            self?.isReachable = session.isReachable
            self?.lastMessage = error?.localizedDescription ?? (session.isReachable ? "Apple Watch connected" : "Waiting for Apple Watch")
            if activationState == .activated { self?.flush() }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.isReachable = false }
    }
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor [weak self] in self?.isReachable = session.isReachable }
    }
}


struct NativeTaskRecord: Codable {
    var id: UUID
    var title: String
    var dueDate: Date
    var isComplete: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct NativeGoalRecord: Codable {
    var id: UUID
    var title: String
    var detail: String
    var isComplete: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct NativeMemoryRecord: Codable {
    var id: UUID
    var title: String
    var content: String
    var createdAt: Date
    var updatedAt: Date
}

struct NativeVaultSnapshot: Codable {
    var version: Int
    var exportedAt: Date
    var tasks: [NativeTaskRecord]
    var goals: [NativeGoalRecord]
    var memories: [NativeMemoryRecord]
}

private struct NativeVaultEnvelope: Codable {
    var version: Int
    var combined: String
}

private struct NativeVaultRemote: Decodable {
    var revision: Int
    var envelope: NativeVaultEnvelope?
}

@MainActor
final class CompassNativeVaultSync: ObservableObject {
    @Published private(set) var message = "Encrypted sync not configured"
    @Published private(set) var recoveryKeyForDisplay: String?
    @Published private(set) var syncing = false

    private let aad = Data("Compass native vault v1".utf8)
    var hasRecoveryKey: Bool { CompassKeychain.readRecoveryKey() != nil }

    func revealRecoveryKey() {
        recoveryKeyForDisplay = CompassKeychain.readRecoveryKey()
    }

    func createRecoveryKey() throws -> String {
        guard !hasRecoveryKey else {
            throw NSError(domain: "CompassVault", code: 7, userInfo: [NSLocalizedDescriptionKey: "A recovery key already exists. Reveal or import a key instead of replacing it."])
        }
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        let key = Data(bytes).base64EncodedString()
        try CompassKeychain.saveRecoveryKey(key)
        recoveryKeyForDisplay = key
        message = "Recovery key created. Save a copy outside this iPhone."
        return key
    }

    func importRecoveryKey(_ value: String) throws {
        guard let data = Data(base64Encoded: value.trimmingCharacters(in: .whitespacesAndNewlines)), data.count == 32 else {
            throw NSError(domain: "CompassVault", code: 1, userInfo: [NSLocalizedDescriptionKey: "Recovery key must be a valid 32-byte Base64 key."])
        }
        try CompassKeychain.saveRecoveryKey(data.base64EncodedString())
        recoveryKeyForDisplay = nil
        message = "Recovery key saved securely."
    }

    func sync(context: ModelContext, backend: CompassBackend) async throws {
        guard !syncing else { return }
        guard backend.isConfigured else { throw NSError(domain: "CompassVault", code: 2, userInfo: [NSLocalizedDescriptionKey: "Connect the private backend first."]) }
        guard let keyString = CompassKeychain.readRecoveryKey(),
              let keyData = Data(base64Encoded: keyString), keyData.count == 32 else {
            throw NSError(domain: "CompassVault", code: 3, userInfo: [NSLocalizedDescriptionKey: "Create or import your cloud recovery key first."])
        }
        syncing = true
        defer { syncing = false }
        let key = SymmetricKey(data: keyData)
        let tasks = try context.fetch(FetchDescriptor<CompassTask>()).map {
            NativeTaskRecord(id: $0.id, title: $0.title, dueDate: $0.dueDate, isComplete: $0.isComplete, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        let goals = try context.fetch(FetchDescriptor<CompassGoal>()).map {
            NativeGoalRecord(id: $0.id, title: $0.title, detail: $0.detail, isComplete: $0.isComplete, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        let memories = try context.fetch(FetchDescriptor<CompassMemory>()).map {
            NativeMemoryRecord(id: $0.id, title: $0.title, content: $0.content, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        let local = NativeVaultSnapshot(version: 1, exportedAt: .now, tasks: tasks, goals: goals, memories: memories)
        let remote: NativeVaultRemote = try await backend.post("/native-vault/read")
        var merged = local
        if let envelope = remote.envelope {
            guard envelope.version == 1, let combined = Data(base64Encoded: envelope.combined) else {
                throw NSError(domain: "CompassVault", code: 4, userInfo: [NSLocalizedDescriptionKey: "Cloud snapshot format is invalid."])
            }
            let box = try AES.GCM.SealedBox(combined: combined)
            let clear = try AES.GCM.open(box, using: key, authenticating: aad)
            let remoteSnapshot = try JSONDecoder.compassVault.decode(NativeVaultSnapshot.self, from: clear)
            guard remoteSnapshot.version == 1,
                  remoteSnapshot.tasks.count <= 50000,
                  remoteSnapshot.goals.count <= 50000,
                  remoteSnapshot.memories.count <= 50000 else {
                throw NSError(domain: "CompassVault", code: 5, userInfo: [NSLocalizedDescriptionKey: "Cloud snapshot failed validation."])
            }
            merged = merge(local, remoteSnapshot)
            try apply(merged, context: context)
        }
        let encoder = JSONEncoder.compassVault
        let clear = try encoder.encode(merged)
        let sealed = try AES.GCM.seal(clear, using: key, authenticating: aad)
        guard let combined = sealed.combined else { throw NSError(domain: "CompassVault", code: 6) }
        let envelopeOut: [String: Any] = ["version": 1, "combined": combined.base64EncodedString()]
        let result: NativeVaultWriteResult = try await backend.post("/native-vault/write", body: ["expected": remote.revision, "envelope": envelopeOut])
        message = "Encrypted sync complete. Cloud revision \(result.revision)."
    }

    private func merge(_ local: NativeVaultSnapshot, _ remote: NativeVaultSnapshot) -> NativeVaultSnapshot {
        func merged<T>(_ lhs: [T], _ rhs: [T], id: (T) -> UUID, updated: (T) -> Date) -> [T] {
            var records = Dictionary(uniqueKeysWithValues: lhs.map { (id($0), $0) })
            for item in rhs {
                let key = id(item)
                if let current = records[key] {
                    if updated(item) > updated(current) { records[key] = item }
                } else { records[key] = item }
            }
            return records.values.sorted { updated($0) < updated($1) }
        }
        return NativeVaultSnapshot(
            version: 1,
            exportedAt: .now,
            tasks: merged(local.tasks, remote.tasks, id: { $0.id }, updated: { $0.updatedAt }),
            goals: merged(local.goals, remote.goals, id: { $0.id }, updated: { $0.updatedAt }),
            memories: merged(local.memories, remote.memories, id: { $0.id }, updated: { $0.updatedAt })
        )
    }

    private func apply(_ snapshot: NativeVaultSnapshot, context: ModelContext) throws {
        let existingTasks = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<CompassTask>()).map { ($0.id, $0) })
        for record in snapshot.tasks {
            if let current = existingTasks[record.id] {
                if record.updatedAt > current.updatedAt {
                    current.title = record.title; current.dueDate = record.dueDate
                    current.isComplete = record.isComplete; current.updatedAt = record.updatedAt
                }
            } else {
                context.insert(CompassTask(id: record.id, title: record.title, dueDate: record.dueDate, isComplete: record.isComplete, createdAt: record.createdAt, updatedAt: record.updatedAt))
            }
        }
        let existingGoals = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<CompassGoal>()).map { ($0.id, $0) })
        for record in snapshot.goals {
            if let current = existingGoals[record.id] {
                if record.updatedAt > current.updatedAt {
                    current.title = record.title; current.detail = record.detail
                    current.isComplete = record.isComplete; current.updatedAt = record.updatedAt
                }
            } else {
                context.insert(CompassGoal(id: record.id, title: record.title, detail: record.detail, isComplete: record.isComplete, createdAt: record.createdAt, updatedAt: record.updatedAt))
            }
        }
        let existingMemories = Dictionary(uniqueKeysWithValues: try context.fetch(FetchDescriptor<CompassMemory>()).map { ($0.id, $0) })
        for record in snapshot.memories {
            if let current = existingMemories[record.id] {
                if record.updatedAt > current.updatedAt {
                    current.title = record.title; current.content = record.content; current.updatedAt = record.updatedAt
                }
            } else {
                context.insert(CompassMemory(id: record.id, title: record.title, content: record.content, createdAt: record.createdAt, updatedAt: record.updatedAt))
            }
        }
        try context.save()
    }
}

private struct NativeVaultWriteResult: Decodable {
    var revision: Int
}

private extension JSONEncoder {
    static var compassVault: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

private extension JSONDecoder {
    static var compassVault: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}


enum CompassWidgetSnapshot {
    static func update(openTasks: Int, goals: Int) {
        let defaults = UserDefaults(suiteName: "group.com.compasslifezero.rebuilt")
        defaults?.set(max(0, openTasks), forKey: "openTasks")
        defaults?.set(max(0, goals), forKey: "openGoals")
        defaults?.set(Date.now.timeIntervalSince1970, forKey: "updatedAt")
        WidgetCenter.shared.reloadAllTimelines()
    }
}

