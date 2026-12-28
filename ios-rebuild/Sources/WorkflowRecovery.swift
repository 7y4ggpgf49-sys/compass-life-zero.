import SwiftUI
import SwiftData

@MainActor final class WorkflowRecovery:ObservableObject {
    static let shared = WorkflowRecovery()
    private let key = "workflow.failures.v1"
    @Published private(set) var delays:[String:RetryPlan] = [:]
    private init() {
        if let data = UserDefaults.standard.data(forKey:key),
           let saved = try? JSONDecoder().decode([String:RetryPlan].self,from:data) { delays = saved }
    }
    private func save() {
        if let data = try? JSONEncoder().encode(delays) { UserDefaults.standard.set(data,forKey:key) }
    }
    func reset(_ id:String) { delays.removeValue(forKey:id); save() }
    func eligible(_ id:String,_ now:Date) -> Bool { delays[id]?.ready(now) ?? true }
    func failed(_ id:String,_ now:Date) {
        var plan = delays[id] ?? RetryPlan()
        plan.failed(now)
        delays[id] = plan
        save()
    }
    func run(_ id:String,perform:() throws -> Void) {
        guard eligible(id,.now), !Task.isCancelled else { return }
        do {
            try perform()
            if delays[id] != nil { reset(id) }
        } catch is CancellationError { return }
        catch { failed(id,.now) }
    }
    func process(_ db:ModelContext,watch:CompassWatchBridge) {
        let container = db.container
        #if !PERSONAL_BUILD
        run("Watch") { try watch.processApproved(db) }
        #endif
        run("Routines") { try CompassRoutine.process(container) }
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
        List {
            Section("Automatic recovery") {
                Text("When a local workflow fails, Compass retries it after 1, 2, 4 and up to 60 minutes while active. Other jobs continue. Remote requests and confirmation steps still require your approval.")
                if engine.delays.isEmpty { Label("No retries waiting",systemImage:"checkmark.circle") }
                ForEach(engine.delays.keys.sorted(),id:\.self) { id in
                    if let delay = engine.delays[id] {
                        VStack(alignment:.leading) {
                            Text(routines.first { $0.id.uuidString == id }?.title ?? id).font(.headline)
                            Text("\(delay.failures) failures • retry after " + delay.next.formatted())
                            Button("Retry now") {
                                engine.reset(id)
                                engine.process(db,watch:watch)
                            }
                        }
                    }
                }
            }
            Section("Encrypted local files") {
                Text("Alerts, timer history, code drafts, custom commands and Watch messages have device-bound encryption and a matching repair copy. Keep an exported database backup and its key separately.")
                if let date = UserDefaults.standard.object(forKey:"compass.repair.last") as? Date {
                    LabeledContent("Last file repaired",value:date.formatted())
                }
                NavigationLink("Checkpoints and offline recovery") { LocalRecovery() }
            }
        }.navigationTitle("Workflow recovery")
    }
}
