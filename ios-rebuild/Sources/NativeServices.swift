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
import UIKit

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

    static func saveRecoveryKey(_ value: String, replacing: Bool = false) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "native-vault-recovery-key"
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = replacing ? SecItemUpdate(query as CFDictionary, attributes as CFDictionary) : errSecItemNotFound
        if status == errSecItemNotFound {
            let item = query.merging(attributes) { _, value in value }
            status = SecItemAdd(item as CFDictionary, nil)
        }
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
    var connectionHints:[String:String]?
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
final class BackendRedirectPolicy: NSObject, URLSessionTaskDelegate {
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
    @Published var selectedModel = UserDefaults.standard.string(forKey:"compass.model.selection") ?? "" {
        didSet { UserDefaults.standard.set(selectedModel,forKey:"compass.model.selection") }
    }
    @Published var useFreeBackup = UserDefaults.standard.bool(forKey:"compass.model.backup") {
        didSet { UserDefaults.standard.set(useFreeBackup,forKey:"compass.model.backup") }
    }
    @Published private(set) var connectionID = UUID()
    private static let transport:URLSession = {
        let settings = URLSessionConfiguration.ephemeral
        settings.timeoutIntervalForResource = 120
        return URLSession(configuration:settings,delegate:BackendRedirectPolicy(),delegateQueue:nil)
    }()

    private func resetConnection() {
        UserDefaults.standard.removeObject(forKey:FridaySpeechPolicy.originKey)
        UserDefaults.standard.removeObject(forKey:"probe.success")
        UserDefaults.standard.removeObject(forKey:"bank.cache.refresh.origin")
        UserDefaults.standard.removeObject(forKey:"finance.monitor.origin")
        UserDefaults.standard.removeObject(forKey: "friday.style.destination")
        FridayReplyMonitor.shared.reset()
        UserDefaults.standard.removeObject(forKey:"friday.reply.origin")
        CompassNativeVaultSync.shared.resetConsent()
        UserDefaults.standard.set(false,forKey:"friday.resumeContext")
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

    func privateSpeechRequest(text:String,speed:Float,voice:String) throws -> URLRequest {
        let defaults = UserDefaults.standard
        let local = defaults.bool(forKey:"compass.assistant.forceLocal") || defaults.bool(forKey:"friday.device.ai")
        guard FridaySpeechPolicy.eligible(text:text,origin:baseURL,consent:defaults.string(forKey:FridaySpeechPolicy.originKey),
            voice:voice,localOnly:local,constrained:ProcessInfo.processInfo.isLowPowerModeEnabled ||
            ProcessInfo.processInfo.thermalState.rawValue >= 2) else { throw URLError(.resourceUnavailable) }
        var request = try makeRequest("/voice/local",body:["text":text,"voice":voice,"speed":speed,
            "confirm":"SYNTHESIZE ON PRIVATE SERVER"])
        request.timeoutInterval = 9
        request.setValue(FridaySpeechPolicy.media,forHTTPHeaderField:"Accept")
        request.setValue("identity",forHTTPHeaderField:"Accept-Encoding")
        return request
    }

    func post<T: Decodable>(_ path: String, body: [String: Any] = [:], observe:((Int,Int?) -> Void)? = nil) async throws -> T {
        let request = try makeRequest(path, body: body)
        let id = connectionID
        let (data, response) = try await Self.transport.data(for: request)
        try Task.checkCancellation()
        guard id == connectionID else { throw CancellationError() }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if let observe {
            let provider = (try? JSONSerialization.jsonObject(with:data) as? [String:Any])?["providerStatus"] as? Int
            observe(http.statusCode,provider)
        }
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
            connectionMessage = error.localizedDescription
        }
    }

    func discoverModels() async {
        struct Catalog: Decodable { let models: [String] }
        let id = connectionID
        modelMessage = "Checking Groq…"
        do {
            let catalog: Catalog = try await post("/chat/models")
            guard id == connectionID, status?.chatProvider == "Groq" else { return }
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
        request.timeoutInterval = 30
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
        guard (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "CompassBackend", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Chat failed (HTTP \(http.statusCode))."])
        }
        throw URLError(.networkConnectionLost)
    }

    func ask(_ question: String, history: [[String: String]], allowBackup: Bool = false,
             specialist: String = "General", recover: Bool = false, automaticModel: Bool = false, partial: (String) -> Void = { _ in }) async throws -> String {
        let id = connectionID
        var body: [String: Any] = ["question": question, "history": Array(history.suffix(8))]
        body["specialist"] = specialist
        // Fixed choices only. A new backend needs its own opt-in. Leave
        // specialists, action planning and the free backup payload unchanged.
        if specialist == "General", let style = FridayStyle.forBackend(origin:baseURL) {
            body["fridayStyle"] = style
        }
        let auto = automaticModel && selectedModel.isEmpty && status?.chatProvider == "Groq"
        if auto && chatModels.isEmpty {
            await discoverModels()
            try Task.checkCancellation()
            guard id == connectionID else { throw CancellationError() }
        }
        if status?.chatProvider == "Groq" {
            if !selectedModel.isEmpty { body["groqModel"] = selectedModel }
            else if automaticModel, let choice = FridayStrategy.model(for: question, catalog: chatModels) {
                body["groqModel"] = choice
            }
        }
        let backupAllowed = allowBackup && useFreeBackup && status?.freeBackup == true
        var started = false
        var changed = false
        let initialModel = selectedModel
        do {
            for attempt in 0...2 {
                try Task.checkCancellation()
                guard id == connectionID, initialModel == selectedModel else { throw CancellationError() }
                do {
                    let answer = try await streamChat(body) { text in
                        started = true
                        partial(text)
                    }
                    if changed, let active = body["groqModel"] as? String {
                        modelMessage = "Recovered using " + active
                    }
                    return answer
                } catch {
                    let failure = error as NSError
                    guard recover, !started, attempt < 2, id == connectionID,
                          CompassRequestPolicy.transient(failure), failure.code != 429 else { throw error }
                    if let alternate = FridayStrategy.alternateModel(body["groqModel"] as? String, catalog:chatModels,
                            automatic:auto && !changed && selectedModel.isEmpty, started:started, error:failure) {
                        body["groqModel"] = alternate
                        changed = true
                    }
                    try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_000_000_000)
                }
            }
            throw URLError(.unknown)
        } catch let error as NSError {
            guard id == connectionID, !started, initialModel == selectedModel, backupAllowed, useFreeBackup, !Task.isCancelled,
                  error.domain == "CompassBackend", [408, 429, 500, 502, 503, 504].contains(error.code)
            else { throw error }
            let reply: CompassChatReply = try await post("/chat/backup", body: [
                "question": question, "confirm": "SEND QUESTION TO FREE BACKUP"
            ])
            guard useFreeBackup, id == connectionID else { throw CancellationError() }
            guard !reply.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw URLError(.badServerResponse)
            }
            return "OpenRouter free backup (primary HTTP \(error.code))\n" + reply.answer
        }
    }

    func disconnectBank(_ link: String, mode: String) async throws {
        struct Reply: Decodable { let removed: Bool }
        guard !busy else { throw URLError(.resourceUnavailable) }
        busy = true
        defer { busy = false }
        accounts = []
        transactions = []
        financeMessage = "Reload to check the current bank connections."
        let response: Reply = try await post("/bank/remove",body:["id":link,"expectedMode":mode])
        guard response.removed else { throw URLError(.badServerResponse) }
    }

    func loadScores(refresh: Bool) async {
        guard !busy, isConfigured else { return }
        busy = true
        defer { busy = false }
        do {
            let result: CompassCreditResponse = try await post(refresh ? "/credit/refresh" : "/credit/records")
            creditRecords = result.records
            financeMessage = refresh ? "Credit feed refreshed." : "Loaded stored credit history."
        } catch { financeMessage = error.localizedDescription }
    }

    func cachedFinancialRecords(bank:Bool,credit:Bool) async throws {
        guard !busy,isConfigured else { throw URLError(.resourceUnavailable) }
        let token = connectionID
        busy = true
        defer { if token == connectionID { busy = false } }
        let records:CompassBankRecords? = bank ? try await post("/bank/records") : nil
        try Task.checkCancellation()
        guard connectionID == token else { throw CancellationError() }
        let scores:CompassCreditResponse? = credit ? try await post("/credit/records") : nil
        try Task.checkCancellation()
        guard connectionID == token else { throw CancellationError() }
        transactions = records?.transactions ?? []
        creditRecords = scores?.records ?? []
        if !bank { accounts = [] }
        financeMessage = "Cached transactions and scores checked. Balances need a separate refresh."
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
            .filter { event in
                guard let start = event.startDate, let end = event.endDate, end >= start else { return false }
                return start < range.end && end > range.start && event.status != .canceled
            }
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
        let repeatRule:AlertRepeat = frequency == "Daily" ? .daily : frequency == "Weekly" ? .weekly : .once
        var when = date
        if repeatRule != .once {
            let fields:Set<Calendar.Component> = repeatRule == .daily ? [.hour,.minute] : [.weekday,.hour,.minute]
            let match = Calendar.current.dateComponents(fields,from:date)
            when = Calendar.current.nextDate(after:.now,matching:match,matchingPolicy:.nextTime) ?? date
        }
        try await AlertHub.shared.remind(title:title,date:when,repeatRule:repeatRule)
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

    enum Group: String, CaseIterable {
        case activity = "Activity"
        case nutrition = "Nutrition"
        case heart = "Heart and recovery"
        case weight = "Weight"
        case workouts = "Workouts"
        case sleep = "Sleep"
    }

    func requestAndLoad(groups: Set<Group>) async {
        guard !loading else { return }
        readings = []
        #if PERSONAL_BUILD
        message = "HealthKit requires provisioning. Import an Apple Health XML export or log entries manually."
        return
        #else
        guard HKHealthStore.isHealthDataAvailable() else { message = "Apple Health is unavailable on this device"; return }
        guard !groups.isEmpty else { message = "Choose Health categories first."; return }
        loading = true
        defer { loading = false }
        let choices: [(Group, HKQuantityTypeIdentifier, String, HKUnit, String)] = [
            (.activity, .stepCount, "Steps", .count(), ""),
            (.activity, .activeEnergyBurned, "Active energy", .kilocalorie(), " kcal"),
            (.activity, .basalEnergyBurned, "Resting energy", .kilocalorie(), " kcal"),
            (.activity, .appleExerciseTime, "Exercise", .minute(), " min"),
            (.activity, .distanceWalkingRunning, "Walking and running", .meter(), " m"),
            (.nutrition, .dietaryWater, "Water", .literUnit(with: .milli), " mL"),
            (.nutrition, .dietaryEnergyConsumed, "Food energy", .kilocalorie(), " kcal"),
            (.nutrition, .dietaryProtein, "Protein", .gram(), " g"),
            (.heart, .heartRate, "Latest heart rate", HKUnit.count().unitDivided(by: .minute()), " bpm"),
            (.heart, .restingHeartRate, "Latest resting pulse", HKUnit.count().unitDivided(by: .minute()), " bpm"),
            (.heart, .heartRateVariabilitySDNN, "Latest HRV (SDNN)", .secondUnit(with: .milli), " ms"),
            (.weight, .bodyMass, "Latest weight", .gramUnit(with: .kilo), " kg")
        ]
        let measures = choices.filter { groups.contains($0.0) }
        var types: Set<HKObjectType> = []
        if groups.contains(.workouts) { types.insert(HKObjectType.workoutType()) }
        for (_, identifier, _, _, _) in measures {
            if let type = HKObjectType.quantityType(forIdentifier: identifier) { types.insert(type) }
        }
        if groups.contains(.sleep), let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(sleep) }
        do {
            let request = try await store.statusForAuthorizationRequest(toShare:[],read:types)
            if request != .unnecessary { try await store.requestAuthorization(toShare: [], read: types) }
            try Task.checkCancellation()
        } catch { message = error.localizedDescription; return }
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
        var failures: [String] = []
        for (group, identifier, label, unit, suffix) in measures {
            guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { continue }
            do {
                var text = "Unavailable"
                if group == .heart || group == .weight {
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
        if groups.contains(.workouts) {
            do {
                let workouts = try await samples(HKObjectType.workoutType(), predicate).compactMap { $0 as? HKWorkout }
                readings.append(Reading(id: "Workouts overlapping today", value: workouts.isEmpty ? "Unavailable" : workouts.count.formatted()))
                for (index, workout) in workouts.enumerated() {
                    let time = workout.startDate.formatted(date: .abbreviated, time: .shortened)
                    let duration = "\(Int(workout.duration / 60)) min"
                    let distance = workout.totalDistance.map { " · " + $0.doubleValue(for: .meter()).formatted() + " m" } ?? ""
                    readings.append(Reading(id: "Workout \(index + 1) · " + time, value: duration + distance))
                }
            } catch { failures.append("Workouts") }
        }
        if groups.contains(.sleep), let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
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
        if !failures.isEmpty { message = "Could not read " + failures.joined(separator: ", ") }
        else if readings.allSatisfy({ $0.value == "Unavailable" }) { message = "No readable data. Health may have no matching records or read access may be restricted." }
        else { message = "Last read " + now.formatted() }
        #endif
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

    private var briefing: [String: Int]?
    private var appointmentNames: [String]?

    func sendBriefing(_ tasks: [CompassTask], goals: [CompassGoal], logs: [DailyRecord], includeHealth: Bool, finance:Bool, appointments:[String]) {
        let now = Date()
        let calendar = Calendar.current
        let open = tasks.filter { !$0.isComplete }
        var values = [
            "today": open.filter { calendar.isDate($0.dueDate, inSameDayAs: now) }.count,
            "late": open.filter { $0.dueDate < calendar.startOfDay(for: now) }.count,
            "finished": goals.filter { $0.isComplete }.count,
            "total": goals.count, "asOf": Int(now.timeIntervalSince1970)
        ]
        if includeHealth {
            for kind in ["Water (oz)", "Protein (g)", "Training (min)", "Sleep (min)"] {
                let rows = logs.filter { $0.category == kind && $0.created <= now && calendar.isDate($0.created, inSameDayAs: now) }
                if !rows.isEmpty { values[kind] = rows.reduce(0) { $0 + $1.amount } }
            }
        }
        if finance {
            for name in ["Income","Expense"] {
                values[name] = logs.filter { $0.category == name && calendar.isDateInToday($0.created) }.reduce(0) { $0 + $1.amount }
            }
        }
        appointmentNames = appointments
        briefing = values
        sendSummary(openTasks: open.count, goals: goals.filter { !$0.isComplete }.count)
    }

    // Preapproval is scoped to this exact share and expires when Compass locks or exits.
    private var authorized = [String:Date]()
    private var expires = Date.distantPast
    func stopApproval() { authorized.removeAll() }
    func processApproved(_ db:ModelContext) throws {
        guard !authorized.isEmpty, !requests.isEmpty, UIApplication.shared.isProtectedDataAvailable,
              UIApplication.shared.applicationState == .active, Date() < expires else { return }
        let items = try db.fetch(FetchDescriptor<CompassTask>())
        let goals = try db.fetch(FetchDescriptor<CompassGoal>()).filter { !$0.isComplete }.count
        for key in requests {
            guard let stamp = authorized[key], let id = taskID(for:key),
                  let item = items.first(where:{ $0.id == id && !$0.isComplete && $0.updatedAt == stamp }) else { continue }
            do { try TaskProgress.toggle(item,context:db) }
            catch {
                authorized.removeValue(forKey:key)
                lastMessage = "Review this task on iPhone. " + error.localizedDescription
                continue
            }
            resolve(key,openTasks:items.filter { !$0.isComplete }.count,goals:goals)
        }
    }

    func share(_ tasks: [CompassTask], goals: Int, approve:Bool = false) {
        stopApproval()
        expires = Date().addingTimeInterval(3600)
        let open = tasks.filter { !$0.isComplete }.sorted { $0.dueDate < $1.dueDate }
        outgoing = open.prefix(10).map { task in
            ["id": task.id.uuidString, "key": UUID().uuidString, "title": String(task.title.prefix(80)), "due": task.dueDate.ISO8601Format()]
        }
        grants = [:]
        for item in outgoing ?? [] {
            if let key = item["key"], let id = item["id"] {
                grants[key] = id
                if approve { authorized[key] = open.first { $0.id.uuidString == id }?.updatedAt }
            }
        }
        requests = []
        persistWatchAccess()
        sendSummary(openTasks: open.count, goals: goals)
    }

    func resolve(_ key: String, openTasks: Int, goals: Int) {
        authorized.removeValue(forKey:key)
        grants.removeValue(forKey: key)
        requests.removeAll { $0 == key }
        persistWatchAccess()
        sendSummary(openTasks: openTasks, goals: goals)
    }

    func revoke(openTasks: Int, goals: Int) {
        stopApproval()
        grants = [:]
        requests = []
        outgoing = []
        appointmentNames = []
        briefing = [:]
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

    nonisolated func session(_ session:WCSession,didReceiveMessage message:[String:Any],replyHandler:@escaping ([String:Any])->Void) {
        let text = message["question"] as? String ?? ""
        Task { @MainActor in
            let answer = await WristQuestions.answer(text)
            replyHandler(["answer":answer])
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        if let id = userInfo["capture"] as? String, let uuid = UUID(uuidString:id),
           let sent = userInfo["sent"] as? Double, let kind = userInfo["kind"] as? String,
           let value = userInfo["amount"] as? Int, let text = userInfo["note"] as? String {
            let message = WristMessage(id:uuid,sent:Date(timeIntervalSince1970:sent),kind:kind,value:value,text:text)
            Task { @MainActor in
                guard WristInbox.shared.receive(message),session.activationState == .activated else { return }
                session.transferUserInfo(["captureReceived":uuid.uuidString])
            }
            return
        }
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
                .map { ["key": $0["key"] ?? "", "title": $0["title"] ?? "", "due": $0["due"] ?? ""] }
            let detail = briefing ?? (session.applicationContext["briefing"] as? [String: Int] ?? [:])
            if let stamp = detail["asOf"], Date().timeIntervalSince1970 - Double(stamp) < 86400 {
                packet["briefing"] = detail
                packet["appointments"] = appointmentNames ?? (session.applicationContext["appointments"] as? [String] ?? [])
            }
            #endif
            try session.updateApplicationContext(packet)
            #if !PERSONAL_BUILD
            appointmentNames = nil
            outgoing = nil
            briefing = nil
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


struct NativeTaskRecord: Codable, Equatable {
    var id: UUID
    var title: String
    var dueDate: Date
    var isComplete: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct NativeGoalRecord: Codable, Equatable {
    var id: UUID
    var title: String
    var detail: String
    var isComplete: Bool
    var createdAt: Date
    var updatedAt: Date
}

struct NativeMemoryRecord: Codable, Equatable {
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
    var removed: Set<String>? = nil
    var drafts: [NativeDraftRecord]? = nil
    var logs: [VaultLogEntry]? = nil

    func items() throws -> [String: VaultItem] {
        // Older clients reject versions they cannot preserve.
        guard VaultLogEntry.validSnapshot(version:version,hasDrafts:drafts != nil,logs:logs),
              (drafts?.count ?? 0) <= 5000, tasks.count <= 50000, goals.count <= 50000, memories.count <= 50000 else {
            throw VaultProblem("Unsupported snapshot or record count.")
        }
        var result = [String: VaultItem]()
        func insert(_ item: VaultItem) throws {
            guard result.updateValue(item, forKey: item.key) == nil else {
                throw VaultProblem("Duplicate record IDs found. No automatic overwrite performed.")
            }
        }
        for task in tasks { try insert(.task(task)) }
        for goal in goals { try insert(.goal(goal)) }
        for memory in memories { try insert(.memory(memory)) }
        for draft in drafts ?? [] {
            try draft.validate()
            try insert(.draft(draft))
        }
        for entry in logs ?? [] { try insert(.log(entry)) }
        return result
    }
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
        guard !syncing else { throw VaultProblem("Wait for sync to finish before changing the key.") }
        try CompassKeychain.saveRecoveryKey(data.base64EncodedString(), replacing: hasRecoveryKey)
        resetConsent()
        recoveryKeyForDisplay = nil
        message = "Recovery key saved securely."
    }

    static let shared = CompassNativeVaultSync()
    @Published private(set) var review: VaultReview?
    @Published private(set) var queued = UserDefaults.standard.string(forKey: "compass.sync.queue") != nil
    @Published private(set) var retryEnabled = UserDefaults.standard.bool(forKey: "compass.sync.foregroundRetry")
    @Published private(set) var autoMinutes = UserDefaults.standard.integer(forKey:"compass.sync.minutes")
    @Published private(set) var logGroups = Set((UserDefaults.standard.stringArray(forKey:"compass.sync.logs") ?? []).compactMap(VaultLogGroup.init(rawValue:)))
    @Published private(set) var includeDrafts = UserDefaults.standard.bool(forKey:"compass.sync.drafts")
    @Published private(set) var lastSync = UserDefaults.standard.object(forKey:"compass.sync.last") as? Date
    @Published private(set) var backgroundEnabled = UserDefaults.standard.bool(forKey:"compass.sync.background")
    private var backgroundRunning = false
    private var backgroundInterrupted = false
    private var lastAttempt: Date?
    private var foreground = false
    private var operation: Task<Void, Never>?
    private var retryTimer: Task<Void, Never>?
    private var retryCount = 0

    func hideKey() { recoveryKeyForDisplay = nil }

    func resetConsent() {
        operation?.cancel()
        clearQueue()
        review = nil
        logGroups = []
        includeDrafts = false
        backgroundEnabled = false
        RoutineRefresh.schedule()
        autoMinutes = 0
        lastSync = nil
        lastAttempt = nil
        for name in ["minutes","drafts","logs","binding","last","background","backgroundStatus"] {
            UserDefaults.standard.removeObject(forKey:"compass.sync." + name)
        }
    }

    func configure(minutes:Int, drafts:Bool, groups:Set<VaultLogGroup>, background:Bool, backend:CompassBackend) throws {
        guard !syncing, review == nil, VaultSyncPolicy.intervals.contains(minutes) else {
            throw VaultProblem("Finish the current sync review first.")
        }
        let binding = try disk(backend).binding
        clearQueue()
        lastAttempt = nil
        autoMinutes = minutes
        includeDrafts = drafts
        logGroups = groups
        UserDefaults.standard.set(groups.map(\.rawValue).sorted(),forKey:"compass.sync.logs")
        UserDefaults.standard.set(binding,forKey:"compass.sync.binding")
        UserDefaults.standard.set(minutes,forKey:"compass.sync.minutes")
        UserDefaults.standard.set(drafts,forKey:"compass.sync.drafts")
        backgroundEnabled = background
        UserDefaults.standard.set(background,forKey:"compass.sync.background")
        UserDefaults.standard.removeObject(forKey:"compass.sync.backgroundStatus")
        RoutineRefresh.schedule()
        message = minutes == 0 ? "Foreground sync is manual." : "Scheduled while unlocked every \(minutes) minutes."
        if background { message += " Background refresh requested." }
    }

    // Only runs in the unlocked, active scene. Automatic checks never replay
    // deletion decisions, wake a locked app, or replace a pending review.
    func checkWhenDue(context:ModelContext, backend:CompassBackend) {
        guard foreground, !syncing, !queued, review == nil, autoMinutes > 0,
              let current = try? disk(backend).binding else { return }
        guard current == UserDefaults.standard.string(forKey:"compass.sync.binding") else {
            resetConsent()
            message = "Connection changed. Re-enable automatic sync to use this account."
            return
        }
        guard VaultSyncPolicy.due(minutes:autoMinutes,lastSync:lastSync,lastAttempt:lastAttempt,now:.now) else { return }
        lastAttempt = Date()
        start(context:context,backend:backend)
    }

    private var backgroundAvailable: Bool {
        VaultSyncPolicy.mayRefresh(enabled:backgroundEnabled, inBackground:UIApplication.shared.applicationState == .background,
                                   protectedData: UIApplication.shared.isProtectedDataAvailable,
                                   unlockedView:foreground || backgroundInterrupted, pendingReview:review != nil, queued:queued)
    }

    // Called only from the registered app refresh handler. Stay in its task so
    // expiration cancels URLSession work. A background pass never commits choices.
    func backgroundRefresh(_ container: ModelContainer) async {
        guard !Task.isCancelled, !syncing, backgroundAvailable,
              VaultSyncPolicy.due(minutes:15,lastSync:lastSync,lastAttempt:lastAttempt,now:.now) else { return }
        let backend = CompassBackend()
        guard let storage = try? disk(backend) else { return }
        guard storage.binding == UserDefaults.standard.string(forKey:"compass.sync.binding") else {
            resetConsent()
            return
        }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        backgroundRunning = true
        syncing = true
        lastAttempt = Date()
        defer { backgroundRunning = false; backgroundInterrupted = false; syncing = false }
        do {
            try check(storage,backend)
            try await prepare(storage,context,backend)
            let detail = backgroundEnabled ? "Background sync completed " + Date.now.formatted()
                : "Automatic sync stopped. Open encrypted sync and check for differences."
            UserDefaults.standard.set(detail,forKey:"compass.sync.backgroundStatus")
        } catch {
            guard !Task.isCancelled, backgroundAvailable else { return }
            let failure = error as NSError
            let transient = failure.domain == NSURLErrorDomain ||
                (failure.domain == "CompassBackend" && [408,429,500,502,503,504].contains(failure.code))
            if !transient { stopAutomatic() }
            let detail = transient ? "Background sync interrupted. Will retry at a later refresh."
                : "Automatic sync stopped. Check the cloud vault manually."
            UserDefaults.standard.set(detail,forKey:"compass.sync.backgroundStatus")
            message = detail
        }
    }

    func verifyCandidate(_ encoded:String, backend:CompassBackend) async throws -> String {
        guard let bytes = Data(base64Encoded:encoded.trimmingCharacters(in:.whitespacesAndNewlines)),
              bytes.count == 32 else { throw VaultProblem("Enter the 32-byte Base64 recovery key.") }
        let remote: NativeVaultRemote = try await backend.post("/native-vault/read")
        guard remote.revision > 0, let envelope = remote.envelope else {
            throw VaultProblem("No current backend vault to verify against.")
        }
        let snapshot = try open(envelope, key:SymmetricKey(data:bytes))
        let count = try snapshot.items().count
        return "Key authenticated revision \(remote.revision) with \(count) records. No key was saved."
    }

    private func open(_ envelope:NativeVaultEnvelope, key:SymmetricKey) throws -> NativeVaultSnapshot {
        guard envelope.version == 1, envelope.combined.utf8.count <= 2_000_000,
              let combined = Data(base64Encoded: envelope.combined) else {
            throw VaultProblem("Cloud snapshot format is invalid.")
        }
        let box = try AES.GCM.SealedBox(combined: combined)
        let clear: Data
        do { clear = try AES.GCM.open(box, using:key, authenticating:aad) }
        catch { throw VaultProblem("Cloud authentication failed. Check the recovery key. No records changed.") }
        return try JSONDecoder.compassVault.decode(NativeVaultSnapshot.self, from: clear)
    }

    func setRetry(_ enabled: Bool) {
        retryEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "compass.sync.foregroundRetry")
        if !enabled { clearQueue() }
    }

    private func clearQueue() {
        retryTimer?.cancel()
        retryTimer = nil
        retryCount = 0
        queued = false
        UserDefaults.standard.removeObject(forKey: "compass.sync.queue")
    }

    func cancelReview() {
        review = nil
        message = "Review discarded. Sync again to load current versions."
    }

    func setForeground(_ active: Bool, context: ModelContext, backend: CompassBackend) {
        foreground = active
        if active && backgroundRunning { backgroundInterrupted = true }
        if !active {
            hideKey()
            operation?.cancel()
            retryTimer?.cancel()
            retryTimer = nil
            review = nil
        } else if retryEnabled && queued && !syncing {
            retryCount = 0
            schedule(context, backend)
        }
    }

    private func disk(_ backend: CompassBackend) throws -> VaultDisk {
        guard backend.isConfigured, let owner = CompassKeychain.read() else {
            throw VaultProblem("Connect the private backend first.")
        }
        guard let encoded = CompassKeychain.readRecoveryKey(),
              let bytes = Data(base64Encoded: encoded), bytes.count == 32 else {
            throw VaultProblem("Create or import your recovery key first.")
        }
        let identity = Data((backend.baseURL + "\u{0}" + owner + "\u{0}" + encoded).utf8)
        let digest = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
        return VaultDisk(binding: digest, key: SymmetricKey(data: bytes))
    }

    private func schedule(_ context: ModelContext, _ backend: CompassBackend) {
        let delays = [5, 30, 120]
        guard foreground, queued, retryEnabled, retryCount < delays.count else { return }
        let delay = delays[retryCount]
        retryCount += 1
        retryTimer?.cancel()
        retryTimer = Task {
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard self.foreground, self.retryEnabled, self.queued, !self.syncing,
                  let binding = try? self.disk(backend).binding,
                  binding == UserDefaults.standard.string(forKey: "compass.sync.queue") else { return }
            self.start(context: context, backend: backend, retry: true)
        }
    }

    func start(context: ModelContext, backend: CompassBackend, retry: Bool = false,
               choices: [String: VaultReview.Choice]? = nil, allowRemoval: Bool = false) {
        guard !syncing, foreground else { return }
        let storage: VaultDisk
        do { storage = try disk(backend) } catch { message = error.localizedDescription; return }
        if (!logGroups.isEmpty || includeDrafts || autoMinutes > 0) && storage.binding != UserDefaults.standard.string(forKey:"compass.sync.binding") {
            resetConsent()
            message = "The account or recovery key changed. Review sync settings before continuing."
            return
        }
        let approved = review
        if choices != nil && approved == nil { return }
        review = nil
        retryTimer?.cancel()
        syncing = true
        if !retry { retryCount = 0 }
        // Save the intent before network I/O. A retry always takes a fresh
        // snapshot and never replays conflict choices or deletion consent.
        if retryEnabled {
            UserDefaults.standard.set(storage.binding, forKey: "compass.sync.queue")
            queued = true
        }
        message = "Checking encrypted cloud revision…"
        operation = Task {
            defer {
                self.syncing = false
                self.operation = nil
                if self.queued && self.retryEnabled { self.schedule(context, backend) }
            }
            do {
                try Task.checkCancellation()
                if context.hasChanges { try context.save() }
                if let approved, let choices {
                    try await self.commit(approved, choices: choices, allowRemoval: allowRemoval,
                                          storage: storage, context: context, backend: backend)
                } else {
                    try await self.prepare(storage, context, backend)
                }
                self.clearQueue()
            } catch {
                let failure = error as NSError
                let transient = failure.domain == NSURLErrorDomain ||
                    (failure.domain == "CompassBackend" && [408,429,500,502,503,504].contains(failure.code))
                if !transient && !Task.isCancelled {
                    self.clearQueue()
                    self.stopAutomatic()
                }
                if failure.domain == "CompassBackend" && failure.code == 409 {
                    self.message = "Cloud changed during sync. Local records were kept. Check again to review."
                } else if Task.isCancelled {
                    self.message = "Sync interrupted. Check the current cloud revision before assuming changes were saved."
                } else {
                    self.message = "Sync incomplete. " + error.localizedDescription
                }
            }
        }
    }

    private func stopAutomatic() {
        if backgroundEnabled {
            backgroundEnabled = false
            UserDefaults.standard.removeObject(forKey:"compass.sync.background")
            UserDefaults.standard.removeObject(forKey:"compass.sync.backgroundStatus")
            RoutineRefresh.schedule()
        }
        autoMinutes = 0
        UserDefaults.standard.removeObject(forKey:"compass.sync.minutes")
    }

    private func check(_ storage: VaultDisk, _ backend: CompassBackend) throws {
        try Task.checkCancellation()
        guard (backgroundRunning ? backgroundAvailable : foreground),
              try disk(backend).binding == storage.binding else {
            throw VaultProblem("Connection or key changed. Check the cloud vault again.")
        }
    }

    private func localItems(_ context: ModelContext, allocate: Bool = false,
                            matching: [VaultLogEntry] = [], known: Set<String> = []) throws -> [String: VaultItem] {
        let tasks = try context.fetch(FetchDescriptor<CompassTask>()).map {
            NativeTaskRecord(id: $0.id, title: $0.title, dueDate: $0.dueDate, isComplete: $0.isComplete, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        let goals = try context.fetch(FetchDescriptor<CompassGoal>()).map {
            NativeGoalRecord(id: $0.id, title: $0.title, detail: $0.detail, isComplete: $0.isComplete, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        let memories = try context.fetch(FetchDescriptor<CompassMemory>()).map {
            NativeMemoryRecord(id: $0.id, title: $0.title, content: $0.content, createdAt: $0.createdAt, updatedAt: $0.updatedAt)
        }
        var local = NativeVaultSnapshot(version: 1, exportedAt: .now, tasks: tasks, goals: goals, memories: memories)
        if includeDrafts {
            local.version = 2
            local.drafts = try VaultDrafts.local(context,allocate:allocate)
        }
        if !logGroups.isEmpty {
            local.version = 3
            local.logs = try VaultDailyLogs.local(context,groups:logGroups,allocate:allocate,cloud:matching,known:known)
        }
        // Match v1's ISO-8601 second precision without modifying stored dates.
        let encoded = try JSONEncoder.compassVault.encode(local)
        return try JSONDecoder.compassVault.decode(NativeVaultSnapshot.self, from: encoded).items()
    }

    private func prepare(_ storage: VaultDisk, _ context: ModelContext, _ backend: CompassBackend) async throws {
        let remote: NativeVaultRemote = try await backend.post("/native-vault/read")
        try check(storage, backend)
        var cloud = [String: VaultItem]()
        var removed = Set<String>()
        guard remote.revision >= 0, remote.revision < Int.max,
              (remote.revision == 0) == (remote.envelope == nil) else { throw VaultProblem("Invalid cloud revision.") }
        var preserved = [NativeDraftRecord]()
        var preservedLogs = [VaultLogEntry]()
        var matching = [VaultLogEntry]()
        if let envelope = remote.envelope {
            let snapshot = try open(envelope,key:storage.key)
            cloud = try snapshot.items()
            removed = snapshot.removed ?? []
            guard removed.isDisjoint(with:cloud.keys) else { throw VaultProblem("Conflicting cloud deletion markers.") }
            for entry in snapshot.logs ?? [] {
                if entry.included(in:logGroups) { matching.append(entry); continue }
                preservedLogs.append(entry)
                cloud.removeValue(forKey:entry.key)
            }
            if !includeDrafts {
                preserved = snapshot.drafts ?? []
                cloud = cloud.filter { !$0.key.hasPrefix("draft:") }
            }
        }
        let known = try storage.known()
        let phone = try localItems(context,allocate:true,matching:matching,known:known)
        let plan = VaultReview(binding: storage.binding, revision: remote.revision, phone: phone,
                                   cloud: cloud, removed: removed, known: known,
                                   includesDrafts:includeDrafts,preservedDrafts:preserved,
                                   logGroups:logGroups,preservedLogs:preservedLogs)
        if !plan.conflicts.isEmpty {
            stopAutomatic()
            if !backgroundRunning { review = plan }
            message = "Cloud revision \(plan.revision). Review \(plan.conflicts.count) differences before syncing. Automatic checks paused."
            return
        }
        try await commit(plan, choices: [:], allowRemoval: false, storage: storage, context: context, backend: backend)
    }

    private func commit(_ plan: VaultReview, choices: [String: VaultReview.Choice], allowRemoval: Bool,
                        storage: VaultDisk, context: ModelContext, backend: CompassBackend) async throws {
        try check(storage, backend)
        guard plan.includesDrafts == includeDrafts, plan.logGroups == logGroups, plan.binding == storage.binding, try localItems(context) == plan.phone else {
            throw VaultProblem("Local records or connection changed. Review fresh versions.")
        }
        let (items, removed) = try plan.resolve(choices, allowRemoval: allowRemoval)
        var snapshot = NativeVaultSnapshot(version: 1, exportedAt: .now, tasks: [], goals: [], memories: [])
        snapshot.removed = removed.isEmpty ? nil : removed
        var drafts = plan.preservedDrafts
        var logs = plan.preservedLogs
        for row in items.values {
            switch row {
            case .task(let task): snapshot.tasks.append(task)
            case .goal(let goal): snapshot.goals.append(goal)
            case .memory(let memory): snapshot.memories.append(memory)
            case .draft(let draft): drafts.append(draft)
            case .log(let entry): logs.append(entry)
            }
        }
        if !drafts.isEmpty || removed.contains(where: { $0.hasPrefix("draft:") }) {
            snapshot.version = 2
            snapshot.drafts = drafts
        }
        if !logs.isEmpty || removed.contains(where: { $0.hasPrefix("log:") }) {
            snapshot.version = 3
            snapshot.logs = logs
        }
        _ = try snapshot.items()
        var revision = plan.revision
        if !plan.conflicts.isEmpty {
            let checkpoint = VaultDisk.Checkpoint(date: .now, revision: revision, conflicts: plan.conflicts)
            let name = "review-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString)"
            try VaultDisk.recovery().save(checkpoint, name: name)
        }
        // A reviewed operation always uses CAS, even when taking the cloud side.
        if items != plan.cloud || removed != plan.removed || !plan.conflicts.isEmpty {
            let clear = try JSONEncoder.compassVault.encode(snapshot)
            let sealed = try AES.GCM.seal(clear, using: storage.key, authenticating: aad)
            guard let combined = sealed.combined, combined.count <= 1_500_000 else {
                throw VaultProblem("Snapshot exceeds the backend limit. Export an offline copy.")
            }
            let envelope: [String: Any] = ["version": 1, "combined": combined.base64EncodedString()]
            let result: NativeVaultWriteResult = try await backend.post("/native-vault/write",
                body: ["expected": revision, "envelope": envelope])
            guard result.revision == revision + 1 else { throw VaultProblem("Unexpected cloud revision. Check again.") }
            revision = result.revision
        }
        try check(storage, backend)
        guard try localItems(context) == plan.phone else {
            throw VaultProblem("Cloud revision \(revision) received. New local edits were kept. Sync again.")
        }
        if items != plan.phone {
            if context.hasChanges { try context.save() }
            do { try apply(snapshot, context: context, unchanged: plan.phone) }
            catch {
                context.rollback()
                throw VaultProblem("Cloud revision \(revision). Local save failed. Sync again. " + error.localizedDescription)
            }
        }
        var known = Set(items.keys).union(removed)
        let previous = try storage.known()
        known.formUnion(previous.filter { key in
            (!includeDrafts && key.hasPrefix("draft:")) || VaultLogGroup.preserve(key,enabled:logGroups)
        })
        try storage.save(known, name:"baseline")
        lastSync = Date()
        UserDefaults.standard.set(lastSync,forKey:"compass.sync.last")
        message = "Encrypted sync complete. Cloud revision \(revision)."
    }

    private func apply(_ snapshot: NativeVaultSnapshot, context: ModelContext, unchanged: [String: VaultItem]) throws {
        let removed = snapshot.removed ?? []
        let existingTasks = try Dictionary(context.fetch(FetchDescriptor<CompassTask>()).map { ($0.id, $0) },
            uniquingKeysWith: { _, _ in throw VaultProblem("Duplicate IDs during local save.") })
        for (id, row) in existingTasks where removed.contains("task:" + id.uuidString) {
            context.delete(row)
        }
        for record in snapshot.tasks {
            if let current = existingTasks[record.id] {
                let item = VaultItem.task(record)
                if unchanged[item.key] != item {
                    current.createdAt = record.createdAt
                    current.title = record.title; current.dueDate = record.dueDate
                    current.isComplete = record.isComplete; current.updatedAt = record.updatedAt
                }
            } else {
                context.insert(CompassTask(id: record.id, title: record.title, dueDate: record.dueDate, isComplete: record.isComplete, createdAt: record.createdAt, updatedAt: record.updatedAt))
            }
        }
        let existingGoals = try Dictionary(context.fetch(FetchDescriptor<CompassGoal>()).map { ($0.id, $0) },
            uniquingKeysWith: { _, _ in throw VaultProblem("Duplicate IDs during local save.") })
        for (id, row) in existingGoals where removed.contains("goal:" + id.uuidString) {
            context.delete(row)
        }
        for record in snapshot.goals {
            if let current = existingGoals[record.id] {
                let item = VaultItem.goal(record)
                if unchanged[item.key] != item {
                    current.createdAt = record.createdAt
                    current.title = record.title; current.detail = record.detail
                    current.isComplete = record.isComplete; current.updatedAt = record.updatedAt
                }
            } else {
                context.insert(CompassGoal(id: record.id, title: record.title, detail: record.detail, isComplete: record.isComplete, createdAt: record.createdAt, updatedAt: record.updatedAt))
            }
        }
        var changedMemoryIDs = Set<UUID>()
        let existingMemories = try Dictionary(context.fetch(FetchDescriptor<CompassMemory>()).map { ($0.id, $0) },
            uniquingKeysWith: { _, _ in throw VaultProblem("Duplicate IDs during local save.") })
        for (id, row) in existingMemories where removed.contains("memory:" + id.uuidString) {
            changedMemoryIDs.insert(id)
            context.delete(row)
        }
        for record in snapshot.memories {
            let memory = VaultItem.memory(record)
            if unchanged[memory.key] != memory { changedMemoryIDs.insert(record.id) }
            if let current = existingMemories[record.id] {
                if unchanged[memory.key] != memory {
                    current.createdAt = record.createdAt
                    current.title = record.title; current.content = record.content; current.updatedAt = record.updatedAt
                }
            } else {
                context.insert(CompassMemory(id: record.id, title: record.title, content: record.content, createdAt: record.createdAt, updatedAt: record.updatedAt))
            }
        }
        if !logGroups.isEmpty {
            try VaultDailyLogs.apply(snapshot,groups:logGroups,context:context,unchanged:unchanged)
        }
        if includeDrafts { try VaultDrafts.apply(snapshot,context:context,unchanged:unchanged) }
        try VaultDisk.invalidateGrants(changedMemoryIDs)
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

