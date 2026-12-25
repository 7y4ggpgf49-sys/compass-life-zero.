import SwiftUI
import WatchKit
import WatchConnectivity
import HealthKit
import UserNotifications
import WidgetKit

@main
struct CompassWatchApp: App {
    @StateObject private var bridge = CompassWatchBridge()
    var body: some Scene {
        WindowGroup {
            CompassWatchHome()
                .environmentObject(bridge)
        }
    }
}

@MainActor
final class CompassWatchBridge: NSObject, ObservableObject, WCSessionDelegate {
    @Published var tasks: [CompassWatchTask] = []
    @Published var status = "Waiting for iPhone sync"
    @Published var steps = 0
    @Published var activeCalories = 0
    @Published var heartRate: Double?
    @Published var workoutRunning = false
    private let healthStore = HKHealthStore()
    private var workoutSession: HKWorkoutSession?
    private var workoutBuilder: HKLiveWorkoutBuilder?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func syncTaskList() {
        guard WCSession.default.activationState == .activated else {
            status = "Open Compass on iPhone to connect"
            return
        }
        WCSession.default.sendMessage(["action": "request_tasks"], replyHandler: { [weak self] reply in
            Task { @MainActor in self?.apply(reply) }
        }, errorHandler: { [weak self] _ in
            Task { @MainActor in self?.status = "Using saved Watch tasks. iPhone is unreachable." }
        })
    }

    func complete(_ task: CompassWatchTask) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[index].isComplete = true
        WCSession.default.transferUserInfo(["action": "complete_task", "id": task.id])
        status = "Completion queued for iPhone sync"
        saveWidgetProgress()
    }

    func capture(_ text: String) {
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        guard !clean.isEmpty else { return }
        WCSession.default.transferUserInfo(["action": "quick_capture", "text": clean, "createdAt": Date().timeIntervalSince1970])
        status = "Quick capture queued for iPhone"
    }

    func requestReminderPermission() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            status = granted ? "Watch reminders enabled" : "Reminder permission was declined"
            return granted
        } catch {
            status = "Reminder permission could not be requested"
            return false
        }
    }

    func scheduleReminder(title: String, after seconds: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = String(title.prefix(100))
        content.body = "Your Compass reminder is due."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, min(seconds, 604800)), repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { [weak self] error in
            Task { @MainActor in self?.status = error == nil ? "Reminder scheduled on Apple Watch" : "Reminder could not be scheduled" }
        }
    }

    func startWorkout(activity: HKWorkoutActivityType = .traditionalStrengthTraining) async {
        guard HKHealthStore.isHealthDataAvailable() else { status = "HealthKit is unavailable"; return }
        var readTypes: Set<HKObjectType> = [HKObjectType.workoutType()]
        if let heartRateType = HKObjectType.quantityType(forIdentifier: .heartRate) { readTypes.insert(heartRateType) }
        do {
            try await healthStore.requestAuthorization(toShare: [HKObjectType.workoutType()], read: readTypes)
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = activity
            configuration.locationType = .indoor
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore, workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            workoutSession = session
            workoutBuilder = builder
            let start = Date()
            session.startActivity(with: start)
            try await builder.beginCollection(at: start)
            workoutRunning = true
            status = "Workout active. End it from this screen when finished."
        } catch {
            status = "Workout could not start. Check Health permissions."
        }
    }

    func endWorkout() async {
        guard let session = workoutSession, let builder = workoutBuilder else { return }
        session.end()
        do {
            try await builder.endCollection(at: .now)
            _ = try await builder.finishWorkout()
            status = "Workout saved to Apple Health"
        } catch {
            status = "Workout ended, but HealthKit could not save the summary"
        }
        workoutSession = nil
        workoutBuilder = nil
        workoutRunning = false
    }

    func refreshActivity() async {
        guard HKHealthStore.isHealthDataAvailable(),
              let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount),
              let energyType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) else { return }
        do {
            try await healthStore.requestAuthorization(toShare: [], read: [stepsType, energyType])
            async let stepValue = todayTotal(for: stepsType, unit: .count())
            async let energyValue = todayTotal(for: energyType, unit: .kilocalorie())
            let (stepCount, calories) = try await (stepValue, energyValue)
            steps = Int(stepCount)
            activeCalories = Int(calories)
        } catch { status = "Activity data is unavailable. Check Health permissions." }
    }

    private func updateHeartRate() {
        guard let type = HKObjectType.quantityType(forIdentifier: .heartRate),
              let quantity = workoutBuilder?.statistics(for: type)?.mostRecentQuantity() else { return }
        let value = quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        if value.isFinite && value > 0 { heartRate = value }
    }

    private func todayTotal(for type: HKQuantityType, unit: HKUnit) async throws -> Double {
        try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: Calendar.current.startOfDay(for: .now), end: .now, options: [])
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, result, error in
                if let error { continuation.resume(throwing: error); return }
                continuation.resume(returning: result?.sumQuantity()?.doubleValue(for: unit) ?? 0)
            }
            healthStore.execute(query)
        }
    }

    private func saveWidgetProgress() {
        let openCount = tasks.filter { !$0.isComplete }.count
        let doneCount = tasks.count - openCount
        let shared = UserDefaults(suiteName: "group.com.compasslifezero.watch")
        shared?.set(doneCount, forKey: "completed")
        shared?.set(tasks.count, forKey: "total")
        WidgetCenter.shared.reloadTimelines(ofKind: "CompassWatchProgress")
    }

    private func apply(_ payload: [String: Any]) {
        guard let rows = payload["tasks"] as? [[String: Any]] else { return }
        tasks = rows.compactMap { row in
            guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
            return CompassWatchTask(id: id, title: String(title.prefix(120)), isComplete: row["isComplete"] as? Bool ?? false)
        }.prefix(30).map { $0 }
        status = "Synced \(tasks.count) tasks"
        saveWidgetProgress()
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            status = error == nil ? "Watch connected" : "Watch connection needs attention"
            if activationState == .activated { syncTaskList() }
        }
    }
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        Task { @MainActor in apply(applicationContext) }
    }
    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        Task { @MainActor in apply(message) }
    }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any] = [:]) {
        Task { @MainActor in
            if userInfo["action"] as? String == "task_list" { apply(userInfo) }
        }
    }
}

extension CompassWatchBridge: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        Task { @MainActor [weak self] in self?.workoutRunning = toState == .running }
    }
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.status = "Workout session failed. Check Health permissions."
            self?.workoutRunning = false
        }
    }
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        Task { @MainActor [weak self] in self?.updateHeartRate() }
    }
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}

struct CompassWatchTask: Identifiable {
    let id: String
    let title: String
    var isComplete: Bool
}

struct CompassWatchHome: View {
    @EnvironmentObject private var bridge: CompassWatchBridge
    @State private var captureText = ""
    @State private var reminderTitle = "Check your next task"
    @State private var restEndsAt: Date?
    @State private var workoutActive = false

    var body: some View {
        TabView {
            taskPage
            workoutPage
            capturePage
            reminderPage
            progressPage
        }
        .tabViewStyle(.verticalPage)
        .task { bridge.syncTaskList(); await bridge.refreshActivity() }
    }

    private var taskPage: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Compass Tasks", systemImage: "checklist").font(.headline)
            if bridge.tasks.isEmpty {
                Text("No tasks synced yet").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(bridge.tasks.filter { !$0.isComplete }.prefix(5)) { task in
                Button { bridge.complete(task) } label: {
                    HStack { Image(systemName: "circle"); Text(task.title).lineLimit(2) }
                }.buttonStyle(.plain)
            }
            Button("Refresh from iPhone") { bridge.syncTaskList() }
                .font(.caption)
        }.padding()
    }

    private var workoutPage: some View {
        VStack(spacing: 8) {
            Label("Workout", systemImage: "figure.strengthtraining.traditional").font(.headline)
            if bridge.workoutRunning {
                Text("Session running").font(.caption)
                if let heartRate = bridge.heartRate { Text("\(Int(heartRate)) bpm").font(.title3.monospacedDigit()) }
                Button("End and save workout") {
                    Task { await bridge.endWorkout() }
                }.tint(.red)
            } else {
                Button("Start strength workout") {
                    Task { await bridge.startWorkout() }
                }
                Button("Start boxing rounds") {
                    Task { await bridge.startWorkout(activity: .boxing) }
                }
            }
            if let restEndsAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text("Rest: \(max(0, Int(restEndsAt.timeIntervalSince(context.date)))) sec")
                        .font(.title3.monospacedDigit())
                }
            }
            Button("Start 60 sec rest") { restEndsAt = Date().addingTimeInterval(60) }
                .font(.caption)
        }.padding()
    }

    private var capturePage: some View {
        VStack(spacing: 8) {
            Label("Quick Capture", systemImage: "mic").font(.headline)
            TextField("Dictate a note", text: $captureText)
                .lineLimit(3)
            Button("Send to Compass") {
                bridge.capture(captureText)
                captureText = ""
            }.disabled(captureText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }.padding()
    }

    private var reminderPage: some View {
        VStack(spacing: 8) {
            Label("Reminders", systemImage: "bell").font(.headline)
            TextField("Reminder title", text: $reminderTitle)
            Button("Remind me in 1 hour") {
                Task { if await bridge.requestReminderPermission() { bridge.scheduleReminder(title: reminderTitle, after: 3600) } }
            }
            Button("Remind me tomorrow") {
                Task { if await bridge.requestReminderPermission() { bridge.scheduleReminder(title: reminderTitle, after: 86400) } }
            }
        }.padding()
    }

    private var progressPage: some View {
        VStack(spacing: 8) {
            Label("Daily Progress", systemImage: "chart.bar").font(.headline)
            Text("\(bridge.steps.formatted()) steps").font(.title3.bold())
            Text("\(bridge.activeCalories.formatted()) active kcal").font(.caption)
            Button("Refresh Health data") { Task { await bridge.refreshActivity() } }
            Text(bridge.status).font(.caption2).foregroundStyle(.secondary)
        }.padding()
    }
}
