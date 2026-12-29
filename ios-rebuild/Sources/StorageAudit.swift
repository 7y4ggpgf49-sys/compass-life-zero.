import SwiftUI
import SwiftData

struct StorageAudit: View {
    @Environment(\.modelContext) private var db
    @State private var results:[String] = []
    @State private var running = false
    @State private var status = ""
    @State private var security = ""
    var body:some View {
        CompassList("StorageAudit",["Read-only data check", "Local encryption"]) {
            Section("Read-only data check") {
                Text("Checks saved identifiers, task dependencies, goal links and routine rules. No entries are sent or deleted.")
                Button("Scan saved records") { run() }.disabled(running)
                if running { ProgressView() }
                if !status.isEmpty { Text(status) }
            }.id("Read-only data check")
            Section("Local encryption") {
                Text("Checks authenticated device files and their repair copies. SwiftData uses iOS file protection. This check does not verify the database, preferences or cloud copies.")
                Button("Verify encrypted device files") {
                    do {
                        let result = try DeviceEnvelope.inspectLocalFiles()
                        security = "\(result.checked) files checked. \(result.unreadable) could not be authenticated. \(result.mirrorIssues) missing or different repair copies."
                    } catch { security = "Could not inspect files. Unlock this device and retry." }
                }
                if !security.isEmpty { Text(security) }
            }.id("Local encryption")
            if !results.isEmpty {
                Section("Review") {
                    ForEach(results,id:\.self) { Text($0) }
                    NavigationLink("Repair task links in Progress") { ProgressDesk() }
                    NavigationLink("Review goal metrics") { GoalDesk() }
                    NavigationLink("Review routines") { RoutineDesk() }
                }
            }
        }.pageIdentity("StorageAudit").navigationTitle("Storage integrity")
    }

    private func run() {
        let container = db.container
        running = true
        results = []
        status = ""
        Task {
            defer { running = false }
            do {
                try db.save()
                let start = Date()
                results = try await Task.detached(priority:.utility) { try Self.audit(container) }.value
                status = (results.isEmpty ? "No issues detected" : "Review the findings below") + " · \(Int(-start.timeIntervalSinceNow * 1000)) ms"
            } catch { status = "Scan interrupted. " + error.localizedDescription }
        }
    }

    nonisolated static func audit(_ container:ModelContainer) throws -> [String] {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        var output = [String]()
        func report(_ text:String,_ n:Int) { if n > 0 { output.append("\(n) · " + text) } }
        let tasks = try context.fetch(FetchDescriptor<CompassTask>()).map(\.id)
        let goals = try context.fetch(FetchDescriptor<CompassGoal>()).map(\.id)
        let taskIDs = Set(tasks), goalIDs = Set(goals)
        report("Duplicate task identifiers",tasks.count-taskIDs.count)
        report("Duplicate goal identifiers",goals.count-goalIDs.count)
        report("Duplicate memory identifiers",ReliabilityPolicy.duplicates(try context.fetch(FetchDescriptor<CompassMemory>()).map(\.id)))
        let records = try context.fetch(FetchDescriptor<DailyRecord>())
        report("Duplicate source identifiers",ReliabilityPolicy.duplicates(records.compactMap(\.sourceID)))
        report("Duplicate synced drafts",ReliabilityPolicy.duplicates(records.compactMap(\.draftSyncID)))
        report("Duplicate synced log identifiers",ReliabilityPolicy.duplicates(records.compactMap(\.logSyncID)))
        let plans = try context.fetch(FetchDescriptor<TaskPlan>())
        var links = [UUID:[UUID]]()
        for plan in plans { links[plan.taskID] = plan.requirements }
        report("Duplicate task plans",plans.count-links.count)
        report("Plans without a task",plans.filter { !taskIDs.contains($0.taskID) }.count)
        report("Missing prerequisite tasks",links.values.flatMap { $0 }.filter { !taskIDs.contains($0) }.count)
        report("Steps blocked by dependency cycles",ReliabilityPolicy.blocked(links))
        report("Missing goal links",plans.compactMap(\.goalID).filter { !goalIDs.contains($0) }.count)
        let metrics = try context.fetch(FetchDescriptor<GoalMetric>()).map(\.goalID)
        report("Orphaned goal metrics",metrics.filter { !goalIDs.contains($0) }.count)
        report("Duplicate goal metrics",ReliabilityPolicy.duplicates(metrics))
        let routines = try context.fetch(FetchDescriptor<CompassRoutine>())
        report("Duplicate routine identifiers",ReliabilityPolicy.duplicates(routines.map(\.id)))
        report("Invalid routine rules",routines.filter { (try? RoutinePolicy.read($0.policyData)) == nil }.count)
        report("Duplicate bill identifiers",ReliabilityPolicy.duplicates(try context.fetch(FetchDescriptor<CompassBill>()).map(\.id)))
        report("Duplicate habit identifiers",ReliabilityPolicy.duplicates(try context.fetch(FetchDescriptor<DailyHabit>()).map(\.id)))
        return output
    }
}
