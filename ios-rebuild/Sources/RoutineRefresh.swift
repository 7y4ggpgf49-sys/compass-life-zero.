import BackgroundTasks
import SwiftData
import UIKit

@MainActor enum RoutineRefresh {
    static let identifier = (Bundle.main.bundleIdentifier ?? "Compass") + ".routine-refresh"
    private static let key = "routine.refresh.allowed"
    private static let calendarKey = "routine.refresh.calendar"
    private static let status = "routine.refresh.status"
    static var allowed: Set<String> { Set(UserDefaults.standard.stringArray(forKey:key) ?? []) }
    static var calendarAllowed: Set<String> { Set(UserDefaults.standard.stringArray(forKey:calendarKey) ?? []) }
    static var routinesEnabled: Bool {
        !allowed.isEmpty && !UserDefaults.standard.bool(forKey:"compass.pauseRoutines")
    }

    static func set(_ id: UUID, enabled: Bool, calendar: Bool = false) {
        var ids = allowed
        var calendarIDs = calendarAllowed
        if enabled { ids.insert(id.uuidString) } else { ids.remove(id.uuidString) }
        if enabled && calendar { calendarIDs.insert(id.uuidString) } else { calendarIDs.remove(id.uuidString) }
        UserDefaults.standard.set(Array(ids),forKey:key)
        UserDefaults.standard.set(Array(calendarIDs),forKey:calendarKey)
        schedule()
    }

    static func schedule() {
        let scheduler = BGTaskScheduler.shared
        scheduler.cancel(taskRequestWithIdentifier: identifier)
        guard Stability.Service.automation.enabled else { return }
        #if !PERSONAL_BUILD
        let workouts = WatchWorkoutSync.enabled
        #else
        let workouts = false
        #endif
        guard MissionEngine.shared.needsRefresh || RecoveryRotation.background || workouts || VitalMonitor.background || AlertHub.shared.background || routinesEnabled || FridayPulse.background || VitalAlerts.background || CompassNativeVaultSync.shared.backgroundEnabled else { return }
        let request = BGAppRefreshTaskRequest(identifier:identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 900)
        do {
            try scheduler.submit(request)
            UserDefaults.standard.removeObject(forKey:"routine.refresh.error")
        } catch {
            UserDefaults.standard.set("iOS could not schedule background refresh. Check Background App Refresh in Settings.", forKey:"routine.refresh.error")
        }
    }

    static func perform() async {
        schedule()
        guard Stability.Service.automation.enabled else { return }
        guard Stability.Service.automation.enabled,!Task.isCancelled, UIApplication.shared.applicationState == .background,
              UIApplication.shared.isProtectedDataAvailable else { return }
        guard let container = try? CompassRebuiltApp.store.get() else { return }
        await MissionEngine.shared.tick(container,background:true)
        if MissionEngine.shared.needsRefresh { schedule() }
        if RecoveryRotation.background { RecoveryRotation.check(container) }
        if VitalMonitor.background { await VitalMonitor.check(container,background:true) }
        #if !PERSONAL_BUILD
        await WatchWorkoutSync.refresh(container)
        #endif
        guard Stability.Service.automation.enabled,!Task.isCancelled, UIApplication.shared.applicationState == .background,
              UIApplication.shared.isProtectedDataAvailable else { return }
        if AlertHub.shared.background { await AlertHub.shared.refresh() }
        guard Stability.Service.automation.enabled,!Task.isCancelled, UIApplication.shared.applicationState == .background,
              UIApplication.shared.isProtectedDataAvailable else { return }
        if routinesEnabled && WorkflowRecovery.shared.readable && WorkflowRecovery.shared.notice.isEmpty {
            do {
                try CompassRoutine.process(container, backgroundIDs:allowed)
                UserDefaults.standard.set("Checked " + Date.now.formatted(), forKey:status)
            } catch {
                UserDefaults.standard.set("Check incomplete. Compass will retry when open.", forKey:status)
            }
        }
        if !Task.isCancelled && FridayPulse.background {
            WorkflowRecovery.shared.run("Friday check") { try FridayPulse.process(container) }
        }
        if Stability.Service.automation.enabled && !Task.isCancelled && VitalAlerts.background { try? await VitalAlerts.check(container) }
        // Run independently of the pause-routines switch. Only explicitly
        // approved vault sync may use the backend during this refresh.
        if Stability.Service.automation.enabled && Stability.Service.synchronization.enabled && !Task.isCancelled { await CompassNativeVaultSync.shared.backgroundRefresh(container) }
    }
}
