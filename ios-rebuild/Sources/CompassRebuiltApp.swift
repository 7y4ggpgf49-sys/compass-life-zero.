import BackgroundTasks
import SwiftUI
import SwiftData

@main
struct CompassRebuiltApp: App {
    @UIApplicationDelegateAdaptor(CompassNotificationsDelegate.self) private var notificationDelegate
    init() {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-FridayCheck") || args.contains("-PresenceCalibration") || args.contains("-Probe") { return }
        #endif
        UserDefaults.standard.register(defaults:["friday.archive":true])
        Stability.shared.begin()
    }
    @State private var retry = 0
    @MainActor private static var opened:ModelContainer?
    @MainActor static var store:Result<ModelContainer, Error> {
        if let opened { return .success(opened) }
        return Result {
            let container = try ModelContainer(for: CompassTask.self, CompassGoal.self, CompassMemory.self, DailyRecord.self, TaskPlan.self, DailyHabit.self, CompassBill.self, CompassRoutine.self, GoalMetric.self, LearningCard.self, CompassProject.self)
            opened = container
            return container
        }
    }
    var body: some Scene {
        WindowGroup {
            #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
            if ProcessInfo.processInfo.arguments.contains("-Probe") { RelaunchProbe() }
            else if ProcessInfo.processInfo.arguments.contains("-PresenceCalibration") {
                PresenceCalibration()
            } else if ProcessInfo.processInfo.arguments.contains("-FridayCheck") {
                FridaySimulatorCheck().modelContainer(FridaySimulatorCheck.fixture)
            } else { normalRoot }
            #else
            normalRoot
            #endif
        }
        .backgroundTask(.appRefresh(RoutineRefresh.identifier)) { await RoutineRefresh.perform() }
    }
    @ViewBuilder private var normalRoot:some View {
            switch Self.store {
            case .success(let container):
                #if PERSONAL_BUILD
                RootView().modelContainer(container)
                #else
                RootView().modelContainer(container).modifier(UniversalLinkReceiver())
                #endif
            case .failure: VStack { ContentUnavailableView("Storage unavailable", systemImage:"lock", description:Text("Unlock your device and reopen Compass. Existing storage has been preserved.")).onAppear { Stability.shared.mark(.storeUnavailable) }
                Button("Retry after unlocking") { retry += 1 }
            }.id(retry)
            }
    }
}

