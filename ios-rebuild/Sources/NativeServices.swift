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
        SecItemDelete(query as CFDictionary)
        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(insert as CFDictionary, nil)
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

    static func remove() {
        SecItemDelete([
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ] as CFDictionary)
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

@MainActor
final class CompassBackend: ObservableObject {
    @Published private(set) var baseURL = UserDefaults.standard.string(forKey: "compass.backend.url") ?? ""
    @Published private(set) var status: CompassBackendStatus?
    @Published private(set) var connectionMessage = "Backend not connected"
    @Published private(set) var accounts: [CompassAccount] = []
    @Published private(set) var transactions: [CompassTransaction] = []
    @Published private(set) var creditRecords: [CompassCreditRecord] = []
    @Published private(set) var busy = false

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
        baseURL = parsed.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        UserDefaults.standard.set(baseURL, forKey: "compass.backend.url")
    }

    func disconnect() {
        CompassKeychain.remove()
        status = nil
        connectionMessage = "Backend disconnected"
        homeFinanceStatus = ""
        accounts = []
        transactions = []
        creditRecords = []
    }

    func post<T: Decodable>(_ path: String, body: [String: Any] = [:]) async throws -> T {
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
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw NSError(domain: "CompassBackend", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message ?? "Backend request failed (\(http.statusCode))."])
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func refreshStatus() async {
        guard isConfigured else { connectionMessage = "Backend not connected"; return }
        struct StatusEnvelope: Decodable { var ok: Bool? }
        do {
            let status: StatusEnvelope = try await post("/status")
            switch status.ok {
            case .some(true): connectionMessage = "Connected"
            case .some(false): connectionMessage = "Backend reported a problem"
            case nil: connectionMessage = "Backend responded without a health result"
            }
        } catch {
            connectionMessage = error.localizedDescription
        }
    }

    func ask(_ question: String, history: [[String: String]], freeRouting: Bool = false) async throws -> String {
        var boundedHistory: [[String: String]] = []
        for entry in history.suffix(8) {
            let role: String = entry["role"] ?? "user"
            guard role == "user" || role == "assistant" else { continue }
            let rawContent: String = entry["content"] ?? ""
            let content: String = String(rawContent.prefix(2000))
            let row: [String: String] = ["role": role, "content": content]
            boundedHistory.append(row)
        }
        for attempt in 0..<3 {
            try Task.checkCancellation()
            do {
                var payload: [String: Any] = ["question": question, "history": boundedHistory]
                if freeRouting {
                    payload["freeFailover"] = true
                    payload["confirm"] = "ALLOW FREE PROVIDER ROUTING"
                }
                let reply: CompassChatReply = try await post("/chat", body: payload)
                guard !reply.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw NSError(domain: "CompassBackend", code: 502, userInfo: [NSLocalizedDescriptionKey: "AI returned an empty answer."])
                }
                return reply.answer
            } catch {
                let failure = error as NSError
                let transient = failure.domain == NSURLErrorDomain && [NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost, NSURLErrorCannotConnectToHost].contains(failure.code)
                guard attempt < 2, transient else { throw error }
                try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 1_000_000_000)
            }
        }
        throw URLError(.unknown)
    }

    func analyzePublicTopic(_ topic: String, allowFallback: Bool) async throws -> CompassChatReply {
        try await post("/agents/think", body: ["topic": topic, "confirm": "ANALYZE PUBLIC TOPIC", "allowFallback": allowFallback])
    }

    struct SpecialistReport: Decodable {
        struct Step: Decodable, Identifiable {
            let id: String
            let role: String
            let status: String
            let answer: String?
        }
        let steps: [Step]
        let complete: Bool
    }

    func runSpecialists(_ topic: String) async throws -> SpecialistReport {
        let steps: [[String: Any]] = [
            ["id": "research", "role": "research", "input": topic, "dependsOn": [String]()],
            ["id": "analysis", "role": "analysis", "input": topic, "dependsOn": ["research"]],
            ["id": "review", "role": "review", "input": topic, "dependsOn": ["research", "analysis"]]
        ]
        return try await post("/agents/coordinate", body: ["steps": steps, "confirm": "RUN PUBLIC SPECIALIST WORKFLOW"])
    }

    func researchScholarly(_ question: String) async throws -> CompassChatReply {
        try await post("/research/scholarly", body: ["question": question])
    }

    func askFreeBackup(_ question: String) async throws -> String {
        let reply: CompassChatReply = try await post("/chat/backup", body: ["question": question, "confirm": "SEND QUESTION TO FREE BACKUP"])
        return reply.answer
    }

    @Published private(set) var homeFinanceStatus = ""
    func refreshFinance() async {
        guard isConfigured else { return }
        busy = true
        defer { busy = false }
        do {
            struct Balances: Decodable { var accounts: [CompassAccount] }
            struct Records: Decodable { var transactions: [CompassTransaction] }
            struct Credit: Decodable { var records: [CompassCreditRecord] }
            async let a: Balances = post("/bank/balances")
            async let t: Records = post("/bank/records")
            async let c: Credit = post("/credit/records")
            let balances = try await a
            guard isConfigured else { return }
            accounts = balances.accounts
            homeFinanceStatus = accounts.isEmpty ? "No linked accounts returned." : "Loaded " + Date.now.formatted(date: .abbreviated, time: .shortened)
            let records = try? await t
            let credit = try? await c
            guard isConfigured else { return }
            transactions = records?.transactions ?? []
            creditRecords = credit?.records ?? []
            if records == nil || credit == nil { homeFinanceStatus += " · Some details unavailable" }
        } catch {
            homeFinanceStatus = "Refresh failed. Previous balances may be out of date."
            connectionMessage = error.localizedDescription
        }
    }
}

@MainActor
final class CompassCalendar: ObservableObject {
    @Published private(set) var events: [EKEvent] = []
    @Published private(set) var message = "Calendar access not requested"
    private let store = EKEventStore()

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
            let granted = try await store.requestFullAccessToEvents()
            guard granted else { message = "Calendar permission denied"; return }
            let start = Calendar.current.startOfDay(for: .now)
            let end = Calendar.current.date(byAdding: .day, value: 30, to: start) ?? start
            events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
                .sorted { $0.startDate < $1.startDate }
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
    @Published private(set) var steps: Double?
    @Published private(set) var activeCalories: Double?
    @Published private(set) var exerciseMinutes: Double?
    @Published private(set) var message = "Health access not requested"
    private let store = HKHealthStore()

    var available: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAndLoad() async {
        guard available else { message = "Apple Health is unavailable on this device"; return }
        let types: Set<HKObjectType> = [
            HKObjectType.quantityType(forIdentifier: .stepCount)!,
            HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)!,
            HKObjectType.quantityType(forIdentifier: .appleExerciseTime)!
        ]
        do {
            try await store.requestAuthorization(toShare: [], read: types)
            async let s = sum(.stepCount, unit: .count())
            async let c = sum(.activeEnergyBurned, unit: .kilocalorie())
            async let e = sum(.appleExerciseTime, unit: .minute())
            let (stepValue, calorieValue, exerciseValue) = try await (s, c, e)
            steps = stepValue
            activeCalories = calorieValue
            exerciseMinutes = exerciseValue
            message = "Read-only Apple Health summary"
        } catch {
            message = error.localizedDescription
        }
    }

    private func sum(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit) async throws -> Double {
        guard let type = HKObjectType.quantityType(forIdentifier: identifier) else { return 0 }
        let start = Calendar.current.startOfDay(for: .now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, result, error in
                if let error { continuation.resume(throwing: error); return }
                continuation.resume(returning: result?.sumQuantity()?.doubleValue(for: unit) ?? 0)
            }
            store.execute(query)
        }
    }
}

private final class CompassRecognitionGate: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !completed else { return false }
        completed = true
        return true
    }
}

@MainActor
final class CompassVoice: ObservableObject {
    @Published private(set) var listening = false
    @Published private(set) var inputLevel: Double = 0
    @Published private(set) var message = "Voice ready"
    private let engine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private let meterSynthesizer = AVSpeechSynthesizer()
    @Published private(set) var outputLevel: Double = 0
    private var meterTask: Task<Void, Never>?
    private var meterGeneration = UUID()

    private let recognizer = SFSpeechRecognizer()
    private var cancelRecognition: (() -> Void)?

    func stopListening() { cancelRecognition?() }

    var isSpeaking: Bool { synthesizer.isSpeaking }

    func waitForSpeech() async throws {
        while synthesizer.isSpeaking {
            try Task.checkCancellation()
            try await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
        meterSynthesizer.stopSpeaking(at: .immediate)
        meterTask?.cancel()
        meterGeneration = UUID()
        outputLevel = 0
    }

    func speak(_ text: String) {
        stopSpeaking()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
        } catch {
            message = error.localizedDescription
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.49
        utterance.pitchMultiplier = 0.94
        utterance.voice = AVSpeechSynthesisVoice(language: "en-IE") ?? AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
        measureSpeech(text)
    }

    // Render a separate PCM copy for an approximate speech envelope.
    // Playback remains on the system synthesizer; timing is not hardware synchronized.
    private func measureSpeech(_ text: String) {
        let generation = meterGeneration
        let copy = AVSpeechUtterance(string: text)
        copy.rate = 0.49
        copy.pitchMultiplier = 0.94
        copy.voice = AVSpeechSynthesisVoice(language: "en-IE") ?? AVSpeechSynthesisVoice(language: "en-US")
        meterSynthesizer.write(copy) { [weak self] buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer, pcm.frameLength > 0,
                  let samples = pcm.floatChannelData?[0] else { return }
            let count = Int(pcm.frameLength)
            var sum = 0.0
            for i in stride(from: 0, to: count, by: 8) {
                let x = Double(samples[i])
                sum += x * x
            }
            let level = min(1.0, sqrt(sum / Double((count + 7) / 8)) * 5)
            Task { @MainActor [weak self] in
                guard let self, self.meterGeneration == generation, self.isSpeaking else { return }
                self.outputLevel = self.outputLevel * 0.6 + level * 0.4
            }
        }
        meterTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            while !Task.isCancelled, let self, self.meterGeneration == generation, self.isSpeaking {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard !Task.isCancelled, let self, self.meterGeneration == generation else { return }
            self.outputLevel = 0
        }
    }

    func listenOnce(localOnly: Bool) async throws -> String {
        guard let recognizer, recognizer.isAvailable else {
            throw NSError(domain: "CompassVoice", code: 1, userInfo: [NSLocalizedDescriptionKey: "Speech recognition is unavailable."])
        }
        guard !localOnly || recognizer.supportsOnDeviceRecognition else {
            throw NSError(domain:"CompassVoice",code:5,userInfo:[NSLocalizedDescriptionKey:"Offline dictation unavailable for this language. Type a command instead."])
        }
        stopSpeaking()
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speech == .authorized else { throw NSError(domain: "CompassVoice", code: 2, userInfo: [NSLocalizedDescriptionKey: "Allow speech recognition in iPhone Settings."]) }
        let microphone = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard microphone else { throw NSError(domain: "CompassVoice", code: 3, userInfo: [NSLocalizedDescriptionKey: "Allow microphone access in iPhone Settings."]) }

        try Task.checkCancellation()
        guard !listening else { throw NSError(domain: "CompassVoice", code: 6, userInfo: [NSLocalizedDescriptionKey: "Already listening."]) }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw NSError(domain: "CompassVoice", code: 7, userInfo: [NSLocalizedDescriptionKey: "No usable microphone route. Reconnect your audio device and try again."])
        }
        return try await withCheckedThrowingContinuation { continuation in
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = localOnly
            request.shouldReportPartialResults = true
            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                request.append(buffer)
                if let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 {
                    let count = Int(buffer.frameLength)
                    var sum: Double = 0
                    for i in stride(from: 0, to: count, by: 8) {
                        let sample = Double(samples[i])
                        sum += sample * sample
                    }
                    let level = min(1.0, sqrt(sum / Double((count + 7) / 8)) * 5)
                    Task { @MainActor [weak self] in
                        guard let self, self.listening else { return }
                        self.inputLevel = self.inputLevel * 0.65 + level * 0.35
                    }
                }
            }
            engine.prepare()
            do {
                try engine.start()
            } catch {
                input.removeTap(onBus: 0)
                continuation.resume(throwing: error)
                return
            }
            inputLevel = 0
            listening = true
            message = "Listening. Speak now."
            let gate = CompassRecognitionGate()
            let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                if let result, !result.isFinal {
                    let partial = result.bestTranscription.formattedString
                    Task { @MainActor [weak self] in
                        if self?.listening == true { self?.message = partial }
                    }
                }
                if let result, result.isFinal, gate.claim() {
                    Task { @MainActor in
                        self?.engine.stop()
                        self?.engine.inputNode.removeTap(onBus: 0)
                        self?.listening = false
                        self?.cancelRecognition = nil
                        continuation.resume(returning: result.bestTranscription.formattedString)
                    }
                } else if let error, gate.claim() {
                    Task { @MainActor in
                        self?.engine.stop()
                        self?.engine.inputNode.removeTap(onBus: 0)
                        self?.listening = false
                        self?.cancelRecognition = nil
                        continuation.resume(throwing: error)
                    }
                }
            }
            self.cancelRecognition = { [weak self] in
                guard gate.claim() else { return }
                task.cancel()
                self?.engine.stop()
                self?.engine.inputNode.removeTap(onBus: 0)
                self?.listening = false
                self?.cancelRecognition = nil
                continuation.resume(throwing: CancellationError())
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                guard gate.claim() else { return }
                task.cancel()
                self.engine.stop()
                self.engine.inputNode.removeTap(onBus: 0)
                self.listening = false
                self.cancelRecognition = nil
                continuation.resume(throwing: NSError(domain: "CompassVoice", code: 4, userInfo: [NSLocalizedDescriptionKey: "Listening timed out."]))
            }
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

    func sendSummary(openTasks: Int, goals: Int) {
        guard WCSession.default.isReachable else {
            lastMessage = "Watch app is not reachable"
            return
        }
        WCSession.default.sendMessage(["openTasks": openTasks, "goals": goals], replyHandler: nil) { [weak self] error in
            Task { @MainActor in self?.lastMessage = error.localizedDescription }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor [weak self] in
            self?.isReachable = session.isReachable
            self?.lastMessage = error?.localizedDescription ?? (session.isReachable ? "Apple Watch connected" : "Waiting for Apple Watch")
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


private struct NativeTaskRecord: Codable {
    var id: UUID
    var title: String
    var dueDate: Date
    var isComplete: Bool
    var createdAt: Date
    var updatedAt: Date
}

private struct NativeGoalRecord: Codable {
    var id: UUID
    var title: String
    var detail: String
    var isComplete: Bool
    var createdAt: Date
    var updatedAt: Date
}

private struct NativeMemoryRecord: Codable {
    var id: UUID
    var title: String
    var content: String
    var createdAt: Date
    var updatedAt: Date
}

private struct NativeVaultSnapshot: Codable {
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

