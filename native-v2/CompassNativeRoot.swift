import SwiftUI
import SwiftData

/// Applies the startup and appearance preferences before the main workspace is shown.
struct CompassNativeRootView: View {
    @AppStorage("compass.native.appearance") private var appearance = "System"
    @AppStorage("compass.native.defaultWorkspace") private var defaultWorkspace = "planning"
    @AppStorage("compass.native.launchDashboard") private var launchDashboard = true
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var watchConnectivity = CompassWatchConnectivity()

    private var initialModule: CompassModule {
        CompassModuleCatalog.all.first(where: { $0.id == defaultWorkspace })
            ?? CompassModuleCatalog.all.first
            ?? CompassModule(id: "planning", name: "Planning", subtitle: "Tasks, goals and schedules",
                             symbol: "calendar", scope: [], status: "Available")
    }

    var body: some View {
        Group {
            if launchDashboard {
                CompassHomeView()
            } else {
                NavigationStack {
                    CompassModuleView(module: initialModule)
                }
            }
        }
        .preferredColorScheme(selectedColorScheme)
        .onAppear { watchConnectivity.configure(context: modelContext) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { watchConnectivity.refresh() }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                if !Task.isCancelled { watchConnectivity.refresh() }
            }
        }
    }

    private var selectedColorScheme: ColorScheme? {
        switch appearance {
        case "Dark": return .dark
        case "Light": return .light
        default: return nil
        }
    }
}
