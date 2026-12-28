import SwiftUI
import SwiftData

@main
struct CompassRebuiltApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
        }
        .modelContainer(for: [CompassTask.self, CompassGoal.self, CompassMemory.self, DailyRecord.self, TaskPlan.self, DailyHabit.self, CompassBill.self, CompassRoutine.self, GoalMetric.self, LearningCard.self, CompassProject.self])
    }
}

