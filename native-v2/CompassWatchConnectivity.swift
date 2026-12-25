import Foundation
import SwiftData
import WatchConnectivity

@MainActor
final class CompassWatchConnectivity: NSObject, ObservableObject, WCSessionDelegate {
    private var modelContext: ModelContext?
    @Published private(set) var status = "Apple Watch sync is ready"

    override init() {
        super.init()
        guard WCSession.isSupported() else {
            status = "Apple Watch connectivity is unavailable"
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func configure(context: ModelContext) {
        modelContext = context
        publishTasks()
    }

    func refresh() {
        publishTasks()
    }

    private func publishTasks() {
        guard let modelContext, WCSession.default.activationState == .activated else { return }
        do {
            let all = try modelContext.fetch(FetchDescriptor<CompassEntry>())
            let rows = all.filter {
                $0.moduleID == "planning" && $0.category.hasPrefix("Task|") && !$0.isComplete
            }.sorted { $0.updatedAt > $1.updatedAt }.prefix(30).map {
                ["id": $0.id.uuidString, "title": String($0.title.prefix(120)), "isComplete": $0.isComplete] as [String: Any]
            }
            try WCSession.default.updateApplicationContext(["tasks": Array(rows)])
            status = "Shared \(rows.count) open tasks with Apple Watch"
        } catch {
            status = "Could not sync tasks to Apple Watch"
        }
    }

    private func handle(_ payload: [String: Any], reply: (([String: Any]) -> Void)? = nil) {
        guard let modelContext else { reply?(["error": "Compass is not ready"]); return }
        switch payload["action"] as? String {
        case "request_tasks":
            do {
                let all = try modelContext.fetch(FetchDescriptor<CompassEntry>())
                let rows = all.filter {
                    $0.moduleID == "planning" && $0.category.hasPrefix("Task|") && !$0.isComplete
                }.sorted { $0.updatedAt > $1.updatedAt }.prefix(30).map {
                    ["id": $0.id.uuidString, "title": String($0.title.prefix(120)), "isComplete": $0.isComplete] as [String: Any]
                }
                reply?(["tasks": Array(rows)])
            } catch { reply?(["error": "Task read failed"]) }
        case "complete_task":
            if let raw = payload["id"] as? String, let id = UUID(uuidString: raw) {
                do {
                    let all = try modelContext.fetch(FetchDescriptor<CompassEntry>())
                    if let task = all.first(where: { $0.id == id && $0.moduleID == "planning" && $0.category.hasPrefix("Task|") }) {
                        task.isComplete = true
                        task.updatedAt = .now
                        try modelContext.save()
                        status = "Watch task completion saved"
                        publishTasks()
                    }
                } catch { status = "Watch task completion could not be saved" }
            }
        case "quick_capture":
            let text = (payload["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.count <= 500 else { return }
            modelContext.insert(CompassEntry(moduleID: "planning", title: String(text.prefix(160)),
                                             details: "Captured from Apple Watch", category: "WatchCapture"))
            do { try modelContext.save(); status = "Watch note saved on iPhone" }
            catch { status = "Watch note could not be saved" }
        default:
            break
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            status = error == nil ? "Apple Watch connected" : "Apple Watch connection needs attention"
            publishTasks()
        }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        Task { @MainActor in handle(message) }
    }
    func session(_ session: WCSession, didReceiveMessage message: [String : Any], replyHandler: @escaping ([String : Any]) -> Void) {
        Task { @MainActor in handle(message, reply: replyHandler) }
    }
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String : Any] = [:]) {
        Task { @MainActor in handle(userInfo) }
    }
}
