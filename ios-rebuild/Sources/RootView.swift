import SwiftUI
import LocalAuthentication

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var unlocked = false
    @State private var authenticating = false
    @State private var status = "Unlock Compass to continue."

    var body: some View {
        Group {
            if unlocked {
                CompassHomeView(onLock: lock)
            } else {
                unlockView
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                lock()
            }
        }
    }

    private var unlockView: some View {
        VStack(spacing: 22) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(Color(red: 0.78, green: 0.67, blue: 0.42))
            Text("Compass")
                .font(.largeTitle.bold())
            Text(status)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Task { await authenticate() }
            } label: {
                Label(authenticating ? "Authenticating…" : "Unlock with Face ID or passcode",
                      systemImage: "faceid")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.55, green: 0.44, blue: 0.24))
            .disabled(authenticating)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    @MainActor
    private func authenticate() async {
        guard !authenticating else { return }
        authenticating = true
        defer { authenticating = false }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            status = "Set a device passcode in iPhone Settings before using Compass."
            return
        }
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock the Compass companion"
            )
            unlocked = success
            status = success ? "Unlocked." : "Authentication was not accepted."
        } catch {
            status = "Authentication cancelled or unavailable. Try again."
        }
    }

    private func lock() {
        unlocked = false
        status = "Compass is locked."
    }
}

private struct CompassHomeView: View {
    let onLock: () -> Void

    var body: some View {
        TabView {
            CompassWebScreen()
                .tabItem { Label("Compass", systemImage: "square.grid.2x2") }
            NativeStatusScreen()
                .tabItem { Label("Device", systemImage: "iphone") }
        }
        .toolbarBackground(.black, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .overlay(alignment: .topTrailing) {
            Button(action: onLock) {
                Image(systemName: "lock.fill")
                    .font(.caption.weight(.semibold))
                    .padding(12)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .padding(.top, 8)
            .padding(.trailing, 12)
            .accessibilityLabel("Lock Compass")
        }
    }
}

private struct NativeStatusScreen: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Clean native foundation") {
                    Label("SwiftUI application shell", systemImage: "checkmark.circle")
                    Label("Device authentication gate", systemImage: "checkmark.circle")
                    Label("Embedded Compass website", systemImage: "checkmark.circle")
                }
                Section("Next native modules") {
                    Text("Calendar, HealthKit, notifications, widgets and voice will be added only after this foundation builds and launches cleanly.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Device status")
        }
    }
}
