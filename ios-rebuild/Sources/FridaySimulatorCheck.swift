#if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
import SwiftUI
import SwiftData
import UIKit

/// CI-only. This scene has no access to the app's saved model container.
@MainActor final class FrameProbe:NSObject,ObservableObject {
    private var link:CADisplayLink?
    private var stamps:[Double] = []
    func begin() {
        let source = CADisplayLink(target:self,selector:#selector(frame(_:)))
        source.add(to:.main,forMode:.common)
        link = source
    }
    @objc private func frame(_ sender:CADisplayLink) { stamps.append(sender.timestamp) }
    func end() -> String {
        link?.invalidate()
        link = nil
        guard stamps.count > 1,let first = stamps.first,let last = stamps.last,last > first else { return "No display ticks" }
        let gaps = zip(stamps.dropFirst(),stamps).map { next,prior in next-prior }
        return "Simulator display callbacks \(stamps.count) • mean Hz \(Double(gaps.count)/(last-first)) • longest gap \(gaps.max() ?? 0)s"
    }
}

struct FridaySimulatorCheck:View {
    static let fixture:ModelContainer = {
        let schema = Schema([CompassTask.self,CompassGoal.self,CompassMemory.self,DailyRecord.self,TaskPlan.self,DailyHabit.self,CompassBill.self,CompassRoutine.self,GoalMetric.self,LearningCard.self,CompassProject.self])
        return try! ModelContainer(for:schema,configurations:[ModelConfiguration(schema:schema,isStoredInMemoryOnly:true)])
    }()
    @Environment(\.modelContext) private var db
    @StateObject private var owner = LivingFriday()
    @StateObject private var voice = CompassVoice()
    @StateObject private var api = CompassBackend()
    @StateObject private var wrist = CompassWatchBridge()
    @StateObject private var probe = FrameProbe()
    @State private var tab = 0
    @State private var result = "Starting"
    var body:some View {
        TabView(selection:$tab) {
            TasksScreen().tag(0).tabItem { Text("Tasks") }
            NavigationStack { WorkloadDesk() }.tag(1).tabItem { Text("Workload") }
        }
        .modifier(FridayAccess(tab:tab))
        .environmentObject(owner).environmentObject(voice).environmentObject(api).environmentObject(wrist)
        .task { await run() }
    }

    @MainActor private func run() async {
        let file = URL.documentsDirectory.appending(path:"FridayCheck.txt")
        func verify(_ value:Bool,_ step:String) throws {
            if !value { throw NSError(domain:"CI",code:1,userInfo:[NSLocalizedDescriptionKey:step]) }
        }
        do {
            for _ in 0..<120 {
                if owner.window?.orb != nil && owner.phase == .active { break }
                try await Task.sleep(for:.milliseconds(100))
            }
            guard let host = owner.window else { throw CocoaError(.fileNoSuchFile) }
            try verify(host.orb != nil && !host.isHidden,"visible orb")
            probe.begin()
            let actions = FridayActions()
            let calendar = CompassCalendar()
            let page = try await FridayRegistry.handle("Open Tasks",context:nil,db:db,actions:actions,calendar:calendar)
            try verify(page?.destination?.id == 15,"task navigation")
            _ = try await actions.respond("add task Measure orbit tomorrow at noon",context:db,calendar:calendar,backend:nil)
            try verify(actions.waiting,"approval gate")
            _ = try await actions.respond("confirm",context:db,calendar:calendar,backend:nil)
            let tasks = try ModelContext(db.container).fetch(FetchDescriptor<CompassTask>())
            try verify(tasks.count == 1 && tasks[0].title.lowercased().contains("measure orbit"),"verified task save")
            tab = 1
            try await Task.sleep(for:.seconds(1))
            try verify(host === owner.window && owner.area == "Planner","navigation preserved the overlay")
            owner.open()
            try await Task.sleep(for:.seconds(1))
            try verify(host.interactive && owner.started,"full conversation")
            owner.minimize()
            try await Task.sleep(for:.seconds(1))
            try verify(!host.interactive && host.orb != nil,"return to orbit")
            owner.say("The task is saved for tomorrow.")
            try await Task.sleep(for:.seconds(1))
            try verify(host.bubble != nil,"attached bubble")
            result = "PASS • navigation, confirmation, in-memory task readback, full conversation and bubble. " + probe.end()
        } catch { result = "FAIL • " + error.localizedDescription + " " + probe.end() }
        try? result.write(to:file,atomically:true,encoding:.utf8)
    }
}
#endif
