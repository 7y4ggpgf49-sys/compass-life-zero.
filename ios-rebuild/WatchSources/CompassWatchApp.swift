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
    @Published var openTasks = 0
    @Published var goals = 0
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

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor [weak self] in
            self?.openTasks = message["openTasks"] as? Int ?? self?.openTasks ?? 0
            self?.goals = message["goals"] as? Int ?? self?.goals ?? 0
            self?.status = "Updated from Compass"
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor [weak self] in
            self?.status = error?.localizedDescription ?? "Connected to Compass"
        }
    }
}

struct WatchHomeView: View {
    @EnvironmentObject private var bridge: WatchDataBridge

    var body: some View {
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
        }
        .padding(.horizontal, 5)
    }

    private func metric(_ title: String, value: Int, symbol: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .foregroundStyle(Color(red: 0.82, green: 0.68, blue: 0.39))
            Text("\(value)").font(.title2.weight(.semibold))
            Text(title).font(.system(size: 8, weight: .medium))
        }
        .frame(maxWidth: .infinity)
    }
}
