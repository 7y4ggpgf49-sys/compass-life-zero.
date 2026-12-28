import SwiftUI
import WatchConnectivity
import UserNotifications

@main
struct CompassWatchApp: App {
    @StateObject private var bridge = WatchDataBridge()

    var body: some Scene {
        WindowGroup {
            WatchCompanion()
                .environmentObject(bridge)
        }
    }
}

@MainActor
final class WatchDataBridge: NSObject, ObservableObject, WCSessionDelegate {
    @Published var openTasks: Int?
    @Published var goals: Int?
    @Published var status = "Waiting for iPhone"

    override init() {
        super.init()
        guard WCSession.isSupported() else {
            status = "Watch connectivity unavailable"
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    struct Offer: Identifiable {
        let id: String
        let title: String
        let due: Date?
    }
    @Published private(set) var briefing = [String: Int]()
    @Published private(set) var offers: [Offer] = []
    @Published private(set) var queued = Set(UserDefaults.standard.stringArray(forKey: "watch.queued") ?? [])

    @Published private(set) var appointments:[String] = []
    func capture(_ kind:String, amount:Int, note:String) -> Bool {
        guard WCSession.default.activationState == .activated else { status = "Connect your Watch and retry."; return false }
        guard note.utf8.count <= 2000 else { status = "Shorten your note."; return false }
        WCSession.default.transferUserInfo(["capture":UUID().uuidString,"kind":kind,"amount":amount,
                                            "note":note,"sent":Date().timeIntervalSince1970])
        status = "Queued for iPhone review."
        return true
    }
    func request(_ item: Offer) {
        guard !queued.contains(item.id), offers.contains(where: { $0.id == item.id }) else { return }
        queued.insert(item.id)
        UserDefaults.standard.set(Array(queued), forKey: "watch.queued")
        flush()
    }

    func flush() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
            status = "Saved for next connection"
            return
        }
        let pending = Set(WCSession.default.outstandingUserInfoTransfers.compactMap { $0.userInfo["completeTask"] as? String })
        for key in queued.subtracting(pending) where offers.contains(where: { $0.id == key }) {
            WCSession.default.transferUserInfo(["completeTask": key])
        }
        status = "Queued for iPhone review"
    }

    nonisolated func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: Error?) {
        guard error != nil else { return }
        Task { @MainActor [weak self] in self?.status = "Transfer failed. Retry pending transfers." }
    }

    private var updatedAt: Double?

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        receive(applicationContext)
    }

    // Accept the original iPhone transport until a timestamped snapshot arrives.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        receive(message)
    }

    private nonisolated func receive(_ message: [String: Any]) {
        guard let tasks = message["openTasks"] as? Int, let goals = message["goals"] as? Int,
              tasks >= 0, goals >= 0 else { return }
        let options = message["offers"] as? [[String: String]] ?? []
        let appointments = message["appointments"] as? [String] ?? []
        let details = message["briefing"] as? [String: Int] ?? [:]
        let stamp = message["updatedAt"] as? Double
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let previous = self.updatedAt, (stamp ?? 0) < previous { return }
            self.appointments = appointments
            self.briefing = details
            self.offers = options.compactMap { row in
                guard let key = row["key"], let title = row["title"] else { return nil }
                return Offer(id: key, title: title, due: row["due"].flatMap { ISO8601DateFormatter().date(from: $0) })
            }
            let allowed = Set(self.offers.map { "due." + $0.id })
            let center = UNUserNotificationCenter.current()
            center.getPendingNotificationRequests { requests in
                let revoked = requests.map(\.identifier).filter { $0.hasPrefix("due.") && !allowed.contains($0) }
                if !revoked.isEmpty { center.removePendingNotificationRequests(withIdentifiers: revoked) }
            }
            self.queued.formIntersection(self.offers.map(\.id))
            UserDefaults.standard.set(Array(self.queued), forKey: "watch.queued")
            self.openTasks = tasks
            self.goals = goals
            if self.updatedAt == nil && !self.queued.isEmpty { self.flush() }
            self.updatedAt = stamp
            if let stamp {
                self.status = "As of " + Date(timeIntervalSince1970: stamp).formatted()
                do { try WCSession.default.updateApplicationContext(["receivedAt": stamp]) }
                catch { self.status += " · Receipt pending" }
            } else {
                self.status = "Updated from Compass"
            }
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if activationState == .activated {
            // WatchConnectivity retains this context between app launches.
            receive(session.receivedApplicationContext)
        } else {
            let reason = error?.localizedDescription ?? "Waiting for iPhone"
            Task { @MainActor [weak self] in self?.status = reason }
        }
    }
}
