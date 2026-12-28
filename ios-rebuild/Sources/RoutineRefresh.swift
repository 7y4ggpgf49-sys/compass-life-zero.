import BackgroundTasks
import SwiftData
import UIKit

@MainActor enum RoutineRefresh {
    static let identifier = (Bundle.main.bundleIdentifier ?? "Compass") + ".routine-refresh"
    private static let key = "routine.refresh.allowed"
    static var allowed: Set<String> { Set(UserDefaults.standard.stringArray(forKey:key) ?? []) }
    static func set(_ id: UUID, enabled: Bool) {
        var ids = allowed
        if enabled { ids.insert(id.uuidString) } else { ids.remove(id.uuidString) }
        UserDefaults.standard.set(Array(ids),forKey:key)
        schedule()
    }
    static func schedule() {
        let scheduler = BGTaskScheduler.shared
        scheduler.cancel(taskRequestWithIdentifier: identifier)
        guard !allowed.isEmpty, !UserDefaults.standard.bool(forKey:"compass.pauseRoutines") else { return }
        let request = BGAppRefreshTaskRequest(identifier:identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 900)
        do { try scheduler.submit(request) }
        catch { UserDefaults.standard.set("Background refresh unavailable. Open Compass to check routines.", forKey:"routine.refresh.status") }
    }
    static func perform() {
        schedule()
        guard UIApplication.shared.isProtectedDataAvailable, !allowed.isEmpty else { return }
        do {
            try CompassRoutine.process(CompassRebuiltApp.store.get(), backgroundIDs:allowed)
            UserDefaults.standard.set("Checked " + Date.now.formatted(), forKey:"routine.refresh.status")
        } catch {
            UserDefaults.standard.set("Check incomplete. Compass will retry when open.", forKey:"routine.refresh.status")
        }
    }
}
