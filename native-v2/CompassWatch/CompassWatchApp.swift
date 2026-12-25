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
    }

    func capture(_ text: String) {
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        guard !clean.isEmpty else { return }
        WCSession.default.transferUserInfo(["action": "quick_capture", "text": clean, "createdAt": Date().timeIntervalSince1970])
        status = "Quick capture queued for iPhone"
    }

    func requestReminderPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            status = granted ? "Watch reminders enabled" : "Reminder permission was declined"
        } catch {
            status = "Reminder permission could not be requested"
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
        let types: Set<HKSampleType> = [HKObjectType.workoutType(), HKObjectType.quantityType(forIdentifier: .heartRate)!]
        do {
            try await healthStore.requestAuthorization(toShare: [HKObjectType.workoutType()], read: types)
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
    }

    private func apply(_ payload: [String: Any]) {
        guard let rows = payload["tasks"] as? [[String: Any]] else { return }
        tasks = rows.compactMap { row in
            guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
            return CompassWatchTask(id: id, title: String(title.prefix(120)), isComplete: row["isComplete"] as? Bool ?? false)
        }.prefix(30).map { $0 }
        status = "Synced \(tasks.count) tasks"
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
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {}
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
        .task { bridge.syncTaskList() }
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
            if workoutActive {
                Text("Session running").font(.caption)
                Button("End and save workout") {
                    Task { await bridge.endWorkout(); workoutActive = false }
                }.tint(.red)
            } else {
                Button("Start strength workout") {
                    Task { await bridge.startWorkout(); workoutActive = true }
                }
                Button("Start boxing rounds") {
                    Task { await bridge.startWorkout(activity: .boxing); workoutActive = true }
                }
            }
            if let restEndsAt {
                Text("Rest: \(max(0, Int(restEndsAt.timeIntervalSinceNow))) sec")
                    .font(.title3.monospacedDigit())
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
                Task { await bridge.requestReminderPermission() }
                bridge.scheduleReminder(title: reminderTitle, after: 3600)
            }
            Button("Remind me tomorrow") {
                Task { await bridge.requestReminderPermission() }
                bridge.scheduleReminder(title: reminderTitle, after: 86400)
            }
        }.padding()
    }

    private var progressPage: some View {
        VStack(spacing: 8) {
            Label("Daily Progress", systemImage: "chart.bar").font(.headline)
            Text("Activity summaries will appear here after HealthKit authorization.")
                .font(.caption).multilineTextAlignment(.center)
            Text(bridge.status).font(.caption2).foregroundStyle(.secondary)
        }.padding()
    }
}

struct CompassWatchComplicationEntry: TimelineEntry {
    let date: Date
    let completed: Int
    let total: Int
}

struct CompassWatchComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> CompassWatchComplicationEntry {
        CompassWatchComplicationEntry(date: .now, completed: 0, total: 0)
    }
    func getSnapshot(in context: Context, completion: @escaping (CompassWatchComplicationEntry) -> Void) {
        completion(CompassWatchComplicationEntry(date: .now, completed: 0, total: 0))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CompassWatchComplicationEntry>) -> Void) {
        let entry = CompassWatchComplicationEntry(date: .now, completed: 0, total: 0)
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(900))))
    }
}

struct CompassWatchComplication: Widget {
    let kind = "CompassWatchProgress"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CompassWatchComplicationProvider()) { entry in
            VStack {
                Image(systemName: "location.north.circle.fill")
                Text(entry.total == 0 ? "Compass" : "\(entry.completed)/\(entry.total)")
            }
        }
        .configurationDisplayName("Compass Progress")
        .description("Open Compass tasks and daily progress.")
        .supportedFamilies([.accessoryCircular, .accessoryInline, .accessoryCorner])
    }
}
