import SwiftUI
import SwiftData

@MainActor final class WorkflowRecovery:ObservableObject {
    static let shared = WorkflowRecovery()
    private let key = "workflow.failures.v1"
    private let file = DeviceEnvelope.file("workflow-retry.v2")
    @Published private(set) var notice = ""
    private(set) var readable = false
    private var unsaved = false
    private var running = Set<String>()
    @Published private(set) var delays:[String:RetryPlan] = [:]
    private init() {
        load()
    }
    func load() {
        // Never replace newer in-memory failures with a stale disk copy.
        if unsaved { save(); return }
        do {
            if let archive = try DeviceEnvelope.load([String:RetryPlan].self,from:file) {
                delays = archive
            } else if let data = UserDefaults.standard.data(forKey:key) {
                delays = try JSONDecoder().decode([String:RetryPlan].self,from:data)
                try DeviceEnvelope.save(delays,to:file)
            }
            UserDefaults.standard.removeObject(forKey:key)
            readable = true
            notice = ""
        } catch {
            readable = false
            notice = "Retry state could not be read. Unlock the device and reload. Saved files were preserved."
        }
    }
    private func save() {
        guard readable else { return }
        do { try DeviceEnvelope.save(delays,to:file); unsaved = false; notice = "" }
        catch { unsaved = true; notice = "Retry changes are in memory only. Automatic retries are suspended. Check free storage and retry saving." }
    }
    func reset(_ id:String) {
        guard readable else { return }
        delays.removeValue(forKey:id)
        save()
    }
    func resume(_ id:String) {
        guard eligibleForReview,delays[id] != nil else { return }
        // Leave the pending key in place until the work actually succeeds.
        delays[id] = RetryPlan()
        save()
    }
    var eligibleForReview:Bool { readable && !unsaved && Stability.Service.automation.enabled }
    func eligible(_ id:String,_ now:Date) -> Bool {
        eligibleForReview && !running.contains(id) && (delays[id]?.ready(now) ?? true)
    }
    func failed(_ id:String,_ now:Date) {
        var plan = delays[id] ?? RetryPlan()
        plan.failed(now)
        delays[id] = plan
        save()
    }
    func run(_ id:String,perform:() throws -> Void) {
        guard eligible(id,.now), !Task.isCancelled else { return }
        running.insert(id)
        defer { running.remove(id) }
        do {
            try perform()
            if delays[id] != nil { reset(id) }
        } catch is CancellationError { return }
        catch { failed(id,.now) }
    }
    func process(_ db:ModelContext,watch:CompassWatchBridge) {
        guard Stability.Service.automation.enabled, !Task.isCancelled else { return }
        if !readable { load() }
        guard readable,!unsaved else { return }
        let container = db.container
        #if !PERSONAL_BUILD
        run("Watch") { try watch.processApproved(db) }
        #endif
        run("Routines") { try CompassRoutine.process(container) }
        if FridayPulse.background && delays["Friday check"] != nil {
            run("Friday check") { try FridayPulse.process(container) }
        }
        run("Review") { try ReviewJournal.prepare(container) }
        run("Specialists") { try ScheduledMissions.process(container) }
    }
}

struct WorkflowRecoveryDesk:View {
    @ObservedObject private var engine = WorkflowRecovery.shared
    @Environment(\.modelContext) private var db
    @EnvironmentObject private var watch:CompassWatchBridge
    @Query private var routines:[CompassRoutine]
    var body:some View {
        CompassList("WorkflowRecoveryDesk",["Automatic recovery", "Encrypted local files"]) {
            NavigationLink("Check storage integrity") { StorageAudit() }
            Section("Automatic recovery") {
                if !engine.notice.isEmpty {
                    Text(engine.notice)
                    Button("Retry encrypted storage") { engine.load() }
                }
                Text("When a local workflow fails, Compass retries it after 1, 2, 4 and up to 60 minutes while active. After 12 failures a job waits for manual review. Other jobs continue. Remote requests and confirmation steps still require your approval.")
                if engine.notice.isEmpty && engine.delays.isEmpty { Label("No retries waiting",systemImage:"checkmark.circle") }
                ForEach(engine.delays.keys.sorted(),id:\.self) { id in
                    if let delay = engine.delays[id] {
                        VStack(alignment:.leading) {
                            Text(routines.first { $0.id.uuidString == id }?.title ?? id).font(.headline).fridayLens()
                            Text(delay.needsReview ? "Automatic retries stopped. Review the cause before resuming." : "\(delay.failures) failures • retry after " + delay.next.formatted())
                            Button("Resume eligible retries") {
                                guard Stability.Service.automation.enabled,engine.notice.isEmpty else { return }
                                engine.resume(id)
                                engine.process(db,watch:watch)
                            }.disabled(!Stability.Service.automation.enabled || !engine.notice.isEmpty)
                        }
                    }
                }
            }.id("Automatic recovery")
            Section("Encrypted local files") {
                Text("Alerts, timer history, code drafts, custom commands and Watch messages have device-bound encryption and a matching repair copy. Keep an exported database backup and its key separately.")
                if let date = UserDefaults.standard.object(forKey:"compass.repair.last") as? Date {
                    LabeledContent("Last file repaired",value:date.formatted())
                }
                NavigationLink("Checkpoints and offline recovery") { LocalRecovery() }
            }.id("Encrypted local files")
        }.pageIdentity("WorkflowRecoveryDesk").navigationTitle("Workflow recovery")
    }
}
