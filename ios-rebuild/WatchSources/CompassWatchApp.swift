import SwiftUI
import WatchConnectivity

@main
struct CompassWatchApp: App {
    @StateObject private var bridge = WatchDataBridge()

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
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
    }
    @Published private(set) var offers: [Offer] = []
    @Published private(set) var queued = Set(UserDefaults.standard.stringArray(forKey: "watch.queued") ?? [])

    func request(_ item: Offer) {
        guard !queued.contains(item.id), WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(["completeTask": item.id])
        queued.insert(item.id)
        UserDefaults.standard.set(Array(queued), forKey: "watch.queued")
        status = "Queued for iPhone review"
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
        let stamp = message["updatedAt"] as? Double
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let previous = self.updatedAt, (stamp ?? 0) < previous { return }
            self.offers = options.compactMap { row in
                guard let key = row["key"], let title = row["title"] else { return nil }
                return Offer(id: key, title: title)
            }
            self.queued.formIntersection(self.offers.map(\.id))
            UserDefaults.standard.set(Array(self.queued), forKey: "watch.queued")
            self.openTasks = tasks
            self.goals = goals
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

struct WatchHomeView: View {
    @EnvironmentObject private var bridge: WatchDataBridge

    var body: some View {
        ScrollView {
        VStack(spacing: 10) {
            Text("COMPASS")
                .font(.caption2.weight(.semibold))
                .tracking(2)
                .foregroundStyle(Color(red: 0.82, green: 0.68, blue: 0.39))
            HStack {
                metric("TASKS", value: bridge.openTasks, symbol: "checkmark.circle")
                metric("GOALS", value: bridge.goals, symbol: "scope")
            }
            Text(bridge.status)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            ForEach(bridge.offers) { item in
                Button {
                    bridge.request(item)
                } label: {
                    VStack {
                        Text(item.title)
                        Text(bridge.queued.contains(item.id) ? "Awaiting review" : "Request completion").font(.caption2)
                    }
                }.disabled(bridge.queued.contains(item.id))
            }
        }
        .padding(.horizontal, 5)
        }.privacySensitive()
    }

    private func metric(_ title: String, value: Int?, symbol: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .foregroundStyle(Color(red: 0.82, green: 0.68, blue: 0.39))
            Text(value.map { $0.formatted() } ?? "—").font(.title2.weight(.semibold))
            Text(title).font(.system(size: 8, weight: .medium))
        }
        .frame(maxWidth: .infinity)
    }
}
