import BackgroundTasks
import SwiftUI
import SwiftData

@main
struct CompassRebuiltApp: App {
    @UIApplicationDelegateAdaptor(CompassNotificationsDelegate.self) private var notificationDelegate
    static let store: Result<ModelContainer, Error> = Result { try ModelContainer(for: CompassTask.self, CompassGoal.self, CompassMemory.self, DailyRecord.self, TaskPlan.self, DailyHabit.self, CompassBill.self, CompassRoutine.self, GoalMetric.self, LearningCard.self, CompassProject.self) }
    var body: some Scene {
        WindowGroup {
            switch Self.store {
            case .success(let container): RootView().preferredColorScheme(.dark).modelContainer(container)
            case .failure: ContentUnavailableView("Storage unavailable", systemImage:"lock", description:Text("Unlock your device and reopen Compass."))
            }
        }
        .backgroundTask(.appRefresh(RoutineRefresh.identifier)) { await RoutineRefresh.perform() }
    }
}

