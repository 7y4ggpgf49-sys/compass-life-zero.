#if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
import SwiftUI
import SwiftData
import UIKit
import CryptoKit

/// CI-only. This scene has no access to the app's saved model container.
@MainActor final class FrameProbe:NSObject,ObservableObject {
    private var link:CADisplayLink?
    private var stamps:[Double] = []
    private var label = "startup"
    private var started = 0.0
    private var spans = [String]()
    private var worst = 0.0
    private var stalled = "none"
    private var pulse:Task<Void,Never>?
    private var slowestWake = 0.0
    private var fromStage = "startup", toStage = "startup"
    // This weak hook is installed only by the synthetic mixed workload.
    // Timings start immediately before the actual tab selection or command.
    static weak var navigation:FrameProbe?
    private var pendingTab:Int?
    private var appearedAt:Double?
    private var tabSpans:[String] = []
    private var tickStage:String?
    private var counters:[String:Int] = [:]
    private var timings:[String] = []
    private var cpuStart:clock_t = 0
    func evaluated(_ key:String) {
        guard pendingTab != nil else { return }
        counters[key,default:0] += 1
    }
    func select(_ tab:Int,stage:String) {
        mark(stage)
        counters.removeAll(keepingCapacity:true)
        cpuStart = clock()
        pendingTab = tab
        appearedAt = nil
        tickStage = nil
    }
    func appeared(_ tab:Int) {
        guard pendingTab == tab,appearedAt == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        appearedAt = now
        tabSpans.append(label+"Appear="+String(Int((now-started)*1000)))
    }
    func measuredSetup(since start:Double) {
        guard pendingTab == 2 else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        tabSpans.append(label+"Setup="+String(Int(elapsed*1000)))
    }
    var rendered:Bool { tickStage == label }
    func mark(_ next:String) {
        let now = ProcessInfo.processInfo.systemUptime
        spans.append(label+"="+String(Int((now-started)*1000)))
        started = now
        label = next
    }
    func begin() {
        link?.invalidate()
        label = "startup"
        timings.removeAll(); tabSpans.removeAll(); pendingTab = nil; appearedAt = nil; tickStage = nil
        started = ProcessInfo.processInfo.systemUptime
        stamps.removeAll(); spans.removeAll(); worst = 0; stalled = "none"
        // A late display callback can span several operations. Measure
        // executor wake delay independently for this simulator fixture.
        pulse?.cancel()
        slowestWake = 0
        pulse = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let before = ProcessInfo.processInfo.systemUptime
                guard let stage = self?.label else { return }
                do { try await Task.sleep(for:.milliseconds(50)) } catch { return }
                let late = max(0,ProcessInfo.processInfo.systemUptime-before-0.05)
                guard let self,!Task.isCancelled else { return }
                if late > self.slowestWake {
                    self.slowestWake = late
                    self.fromStage = stage
                    self.toStage = self.label
                }
            }
        }
        let source = CADisplayLink(target:self,selector:#selector(frame(_:)))
        source.add(to:.main,forMode:.common)
        link = source
    }
    @objc private func frame(_ sender:CADisplayLink) {
        // A CADisplayLink delivery can describe a display interval that
        // preceded onAppear. Ignore those for the transition measurement.
        if pendingTab != nil,let appearedAt,sender.timestamp >= appearedAt {
            tabSpans.append(label+"Tick="+String(Int((sender.timestamp-started)*1000)))
            let wall = ProcessInfo.processInfo.systemUptime-started
            let cpu = Double(clock()-cpuStart)/Double(CLOCKS_PER_SEC)
            let counts = counters.keys.sorted().map { $0 + "=" + String(counters[$0] ?? 0) }.joined(separator:",")
            timings.append(label+"[processCPU="+String(Int(cpu*1000))+",callbackWall="+String(Int(wall*1000))+","+counts+"]")
            tickStage = label
            pendingTab = nil
        }
        if let last = stamps.last,sender.timestamp-last > worst {
            worst = sender.timestamp-last
            stalled = label
        }
        stamps.append(sender.timestamp)
    }
    func end() -> String {
        link?.invalidate()
        link = nil
        if Self.navigation === self { Self.navigation = nil }
        pulse?.cancel(); pulse = nil
        guard stamps.count > 1,let first = stamps.first,let last = stamps.last,last > first else { return "No display ticks" }
        mark("end")
        let gaps = zip(stamps.dropFirst(),stamps).map { next,prior in next-prior }
        let wake = " • wake delay "+String(slowestWake)+"s from "+fromStage+" to "+toStage
        let navigationDetails = tabSpans.isEmpty ? "" : " • tab ms " + tabSpans.joined(separator:",")
        return "Simulator display callbacks \(stamps.count) • mean Hz \(Double(gaps.count)/(last-first)) • longest gap \(gaps.max() ?? 0)s • observed during \(stalled) • wall ms "+spans.joined(separator:",")+wake+navigationDetails+" • tab diagnostics "+timings.joined(separator:";")
    }
}

struct FridaySimulatorCheck:View {
    static let fixture = makeStore()
    private static func makeStore() -> ModelContainer {
        let schema = Schema([CompassTask.self,CompassGoal.self,CompassMemory.self,DailyRecord.self,TaskPlan.self,DailyHabit.self,CompassBill.self,CompassRoutine.self,GoalMetric.self,LearningCard.self,CompassProject.self])
        return try! ModelContainer(for:schema,configurations:[ModelConfiguration(schema:schema,isStoredInMemoryOnly:true)])
    }
    @Environment(\.modelContext) private var db
    @StateObject private var owner = LivingFriday()
    @StateObject private var voice = CompassVoice()
    @StateObject private var api = CompassBackend()
    @StateObject private var wrist = CompassWatchBridge()
    @StateObject private var probe = FrameProbe()
    @State private var tab = 0
    @State private var result = "Starting"
    @State private var catalogID = 0
    @ObservedObject private var layouts = StudioStore.shared
    @AppStorage("recovery.pause.effects") private var safeAppearance = false
    @State private var mounted = 0
    @State private var catalogResult = ""
    @ViewBuilder private var home: some View {
        // Presentation seeds a local metric only. Enter through the shipping
        // Today → Quick commands route so navigation is exercised as well.
        if ProcessInfo.processInfo.arguments.contains("-FridayEditors") {
            NavigationStack {
                List {
                    NavigationLink("Travel checklist") { PackingTool() }
                    NavigationLink("Time zones") { FlightClock() }
                    NavigationLink("Check-in") { MoodEntry() }
                    NavigationLink("Connection checks") { LiveAccess() }
                }.navigationTitle("Editor checks")
            }
        } else if let item = WorkspaceEntry.all.first(where:{ $0.id == catalogID }) {
            NavigationStack {
                item.screen.id(item.id).onAppear { mounted = item.id }
            }.id(item.id)
        } else { HomeScreen(tab:$tab) }
    }
    @MainActor private func walkRoutes() async {
        for item in WorkspaceEntry.all {
            catalogID = item.id
            for _ in 0..<100 {
                if mounted == item.id && owner.phase == .active && owner.surfaceFrames.isEmpty { break }
                try? await Task.sleep(for:.milliseconds(100))
            }
            guard mounted == item.id,owner.surfaceFrames.isEmpty else { catalogResult = "Mount failed " + item.title; return }
            owner.submitOrbit("Help here")
            for _ in 0..<100 {
                if owner.orbitQuestion == nil && !owner.busy && owner.text.hasPrefix(item.title + ".") { break }
                try? await Task.sleep(for:.milliseconds(80))
            }
            guard owner.text.hasPrefix(item.title + "."),tab == 0 else {
                catalogResult = "Context failed " + item.title + " / " + owner.visibleGuide
                return
            }
            owner.text = ""
        }
        catalogResult = "Checked " + String(WorkspaceEntry.all.count)
    }
    var body:some View {
        AssistantScreen { conversation in
            AnyView(
                CompassDestinations(tab:$tab,order:safeAppearance ? [0,1,2,3,4] : layouts.current.tabs,
                    today:home,conversation:conversation,onLock:{})
            )
        }
        .modifier(SimulatorGuideHost())
        .studioRoot()
        .overlay { if !catalogResult.isEmpty { Text(catalogResult).accessibilityIdentifier("catalog.result") } }
        .environmentObject(owner).environmentObject(voice).environmentObject(api).environmentObject(wrist)
        .task {
            let flags = ProcessInfo.processInfo.arguments
            if flags.contains("-FridayPresentation") {
                let row = DailyRecord("Water (oz)","Synthetic local presentation",31)
                guard let day = Calendar.current.date(byAdding:.day,value:-2,to:Date()) else { return }
                row.created = day
                db.insert(row)
                do { try db.save() } catch { catalogResult = "Could not save the isolated presentation record." }
            } else if flags.contains("-FridayCatalog") { await walkRoutes() }
            else if flags.contains("-FridayBubbleCheck") {
                for _ in 0..<120 {
                    if owner.phase == .active && owner.surfaceFrames.isEmpty { break }
                    try? await Task.sleep(for:.milliseconds(100))
                }
                if flags.contains("-FridayLongReply") {
                    owner.say(String(repeating:"Here is the next part of our conversation. ",count:5))
                } else { owner.say("Your task is saved for tomorrow.",proactive:true) }
            } else if !flags.contains("-FridayTouch") { await run() }
        }
    }

    // Use a one-time key. Never read or replace an installed recovery key.
    @MainActor private func checkBackup(taskID:UUID) throws {
        let isolated = Self.makeStore()
        var interview = LifeInterview()
        try interview.record(["bill":"Studio","cost":"12","due":"2027-05-02","frequency":"Monthly","habit":"Read","habitDays":"3"],status:.confirmed,source:"Fixture",approved:true)
        let proposed = LifeCreation.proposed(interview)
        guard proposed.count == 2 else { throw LifeIssue.invalid }
        for item in proposed {
            let edit = ModelContext(isolated)
            try LifeRecordTransaction.stage(item,in:edit,undo:false)
            try edit.save()
            let check = ModelContext(isolated)
            guard try LifeRecordTransaction.present(item,in:check) else { throw LifeIssue.invalid }
            do {
                try LifeRecordTransaction.stage(item,in:check,undo:false)
                throw LifeIssue.invalid
            } catch LifeIssue.stale {}
            try LifeRecordTransaction.stage(item,in:check,undo:true)
            try check.save()
            guard try !LifeRecordTransaction.present(item,in:ModelContext(isolated)) else { throw LifeIssue.invalid }
        }
        let writer = ModelContext(isolated)
        writer.insert(CompassTask(id:taskID,title:"Restore task"))
        let goal = CompassGoal(title:"Synthetic goal")
        let date = Date().addingTimeInterval(86400)
        writer.insert(goal)
        writer.insert(CompassMemory(title:"Test",content:"Synthetic note"))
        writer.insert(DailyRecord("Water","Test",1))
        writer.insert(TaskPlan(taskID:taskID,goal:goal.id))
        writer.insert(DailyHabit(title:"Walk",target:4))
        writer.insert(CompassBill(title:"Synthetic bill",cents:321,due:date))
        writer.insert(CompassRoutine(title:"Test",steps:["Review"],next:date,interval:7))
        writer.insert(GoalMetric(goalID:goal.id,target:3,achieved:1,unit:"items",deadline:date))
        writer.insert(LearningCard(question:"One?",answer:"1"))
        writer.insert(CompassProject(title:"Sample",shoot:false,scheduled:date))
        try writer.save()
        let secret = SymmetricKey(size:.bits256)
        let pass = secret.withUnsafeBytes { Data($0).base64EncodedString() }
        let snapshot = try LocalSnapshot.capture(ModelContext(isolated))
        let data = try JSONEncoder().encode(snapshot)
        let sealed = try AES.GCM.seal(data,using:secret,authenticating:LocalSnapshot.purpose)
        guard let bytes = sealed.combined else { throw CocoaError(.fileReadCorruptFile) }
        let reopened = try LocalSnapshot.open(bytes,temporaryKey:pass)
        for resume in [false,true] {
            let report = try reopened.rehearsal(resume:resume)
            guard report.hasPrefix("All 11 backup records matched") else { throw VaultProblem(report) }
        }
    }

    @MainActor private func run() async {
        let file = URL.documentsDirectory.appending(path:"FridayCheck.txt")
        func verify(_ value:Bool,_ step:String) throws {
            if !value { throw NSError(domain:"CI",code:1,userInfo:[NSLocalizedDescriptionKey:step]) }
        }
        do {
            for _ in 0..<120 {
                if owner.window != nil && owner.phase == .active { break }
                try await Task.sleep(for:.milliseconds(100))
            }
            #if PERSONAL_BUILD
            try verify(WorkspaceEntry.all.count == 65,"Personal route count")
            #endif
            try MissionDiagnostic.check()
            try StudioStore.checkRecovery()
            for topic in ReminderTopic.allCases {
                if let target = topic.destination { try verify(StudioStore.routes.contains(target),"Invalid reminder target") }
            }
            for entry in WorkspaceEntry.all {
                try verify(FridayRegistry.validRoute(entry),"Workspace command mismatch: " + entry.title)
                try verify(WorkspaceKnowledge.guide(entry.title)?.route == entry.id, "Missing context: " + entry.title)
                try verify(WorkspaceKnowledge.answer("help here",page:entry.title)?.contains(entry.title) == true,"Missing help: " + entry.title)
            }
            try verify(owner.surfaceFrames.isEmpty && owner.phase == .active,"unobstructed workspace")
            let identity = ObjectIdentifier(owner)
            probe.begin()
            probe.mark("guidance")
            try await Task.sleep(for:.milliseconds(350))
            try verify(owner.surfaceFrames.isEmpty && owner.bubbleFrame.isEmpty,"standby")
            probe.mark("route")
            let actions = FridayActions()
            let calendar = CompassCalendar()
            let page = try await FridayRegistry.handle("Open Tasks",context:nil,db:db,actions:actions,calendar:calendar)
            try verify(page?.destination?.id == 15,"task navigation")
            _ = try await actions.respond("add task Measure orbit tomorrow at noon",context:db,calendar:calendar,backend:nil)
            try verify(actions.waiting,"approval gate")
            _ = try await actions.respond("confirm",context:db,calendar:calendar,backend:nil)
            probe.mark("readback")
            let tasks = try ModelContext(db.container).fetch(FetchDescriptor<CompassTask>())
            try verify(tasks.count == 1 && tasks[0].title.lowercased().contains("measure orbit"),"verified task save")
            @MainActor func settle(_ condition: () -> Bool) async throws {
                for _ in 0..<60 {
                    try await Task.sleep(for:.milliseconds(100))
                    if condition() { return }
                }
            }
            probe.mark("priorities")
            let review = try await FridayRegistry.handle("Check my next move",context:nil,db:db,actions:actions,calendar:calendar)
            try verify(review?.message.lowercased().contains("measure orbit") == true,"shared priority readback")
            probe.mark("receipt")
            let fixture = Self.makeStore()
            let batch = try FridayBatch(commands:[.journal("Isolated receipt check")],in:fixture)
            let firstSave = try batch.apply(in:fixture)
            try verify(firstSave.hasPrefix("Saved."),"receipt save")
            var stopped = false
            do { _ = try batch.apply(in:fixture) } catch { stopped = true }
            let rows = try ModelContext(fixture).fetch(FetchDescriptor<DailyRecord>())
            try verify(stopped && rows.filter{$0.category == "Journal"}.count == 1 &&
                       rows.filter{$0.category == "Friday approval"}.count == 1,"batch replay protection")
            let plan = ActionPlan.chain(["Fixture outline","Fixture review"])
            let planResult = try plan.apply(ModelContext(fixture))
            try verify(planResult.hasPrefix("Saved 2"),"plan link readback")
            FrameProbe.navigation = probe
            // Wait for the destination to actually mount, then for the next
            // display callback. Never equate a changed binding with a frame.
            for first in [true,false] {
                probe.select(1,stage:first ? "lifeFirst" : "lifeReturn")
                if first { tab = 1 } else { owner.minimize() }
                try await settle { probe.rendered && !owner.expanded && tab == 1 && owner.area == "Life" && owner.surfaceFrames.isEmpty }
                try verify(probe.rendered && !owner.expanded && tab == 1 && owner.area == "Life" && identity == ObjectIdentifier(owner) && owner.surfaceFrames.isEmpty,"Life mount and shared session")
                probe.select(2,stage:first ? "fridayFirst" : "fridayReturn")
                owner.open()
                try await settle { probe.rendered && owner.expanded && tab == 2 && owner.surfaceFrames.isEmpty }
                try verify(probe.rendered && owner.expanded && tab == 2 && owner.surfaceFrames.isEmpty,"Friday mount and full conversation")
            }
            probe.mark("minimize")
            owner.minimize()
            try await settle { !owner.expanded && tab == 1 && owner.surfaceFrames.isEmpty }
            try verify(!owner.expanded && tab == 1 && owner.surfaceFrames.isEmpty,"return to Life")
            probe.mark("firstBubble")
            owner.say("The task is saved for tomorrow.")
            try await settle { !owner.bubbleFrame.isEmpty }
            try verify(!owner.bubbleFrame.isEmpty,"attached bubble")
            let original = owner.lastBubble
            try verify(!original.isEmpty,"last bubble retained")
            probe.mark("pin")
            owner.bubblePinned = true
            owner.say("A second message")
            try verify(owner.text == original,"pin protects current message")
            owner.dismissRequested = true
            for _ in 0..<60 {
                if owner.text == "A second message" { break }
                try await Task.sleep(for:.milliseconds(100))
            }
            try verify(owner.text == "A second message","dismiss and assemble queued message")
            probe.mark("dismiss")
            owner.dismissRequested = true
            for _ in 0..<60 {
                if owner.text.isEmpty { break }
                try await Task.sleep(for:.milliseconds(100))
            }
            try verify(owner.text.isEmpty && !owner.absorbing,"absorption ends")
            probe.mark("reopen")
            owner.reopenBubble()
            try verify(owner.bubblePinned && owner.text == "A second message","reopen last bubble")
            let metrics = probe.end()+" • idle overlay absent"
            try checkBackup(taskID:tasks[0].id)
            let workflow = "run workflow add task Rehearse launch tomorrow at noon then list urgent tasks"
            _ = try await actions.workflow(workflow,db:db)
            try verify(actions.waiting,"workflow requires approval")
            let before = try ModelContext(db.container).fetchCount(FetchDescriptor<CompassTask>())
            try verify(before == 1,"workflow preview is read only")
            _ = try await actions.respond("confirm",context:db,calendar:calendar,backend:nil)
            let after = try ModelContext(db.container).fetch(FetchDescriptor<CompassTask>())
            try verify(after.count == 2 && after.contains { $0.title.lowercased().contains("rehearse launch") },"verified workflow")
            owner.say("Would you like to review your tasks?",proactive:true)
            for _ in 0..<30 {
                if owner.suggestions.isEmpty { break }
                try await Task.sleep(for:.milliseconds(100))
            }
            try verify(owner.suggestions.isEmpty && tab == 1,"conversation delivered on Life")
            result = "PASS • 11-record encrypted recovery in both routine modes, navigation, confirmation, in-memory task readback, full conversation and bubble. " + metrics
        } catch { result = "FAIL • " + error.localizedDescription + " " + probe.end() }
        result += " • " + "visible surfaces "+String(owner.surfaceFrames.count) + "\n"
        try? result.write(to:file,atomically:true,encoding:.utf8)
    }
}

/// No production records, microphone, model requests or private text in this view.
final class ProjectionCadence:@unchecked Sendable {
    static let shared = ProjectionCadence()
    private let lock = NSLock()
    private var frames = 0,first = 0.0,last = 0.0,worst = 0.0
    func rendered() {
        lock.withLock {
            let t = ProcessInfo.processInfo.systemUptime
            if frames == 0 { first = t }
            else { worst = max(worst,t-last) }
            frames += 1
            last = t
        }
    }
    func report() -> String {
        lock.withLock {
            guard frames >= 2,last > first else { return "Projection cadence unavailable" }
            return "Projection draw callbacks \(frames) • mean Hz \(Double(frames-1)/(last-first)) • longest gap \(worst)s"
        }
    }
}

struct PresenceCalibration:View {
    @State private var speaking = false
    @State private var ready = false
    @StateObject private var probe = FrameProbe()
    private let film = ProcessInfo.processInfo.arguments.contains("-ProjectionFilm")
    var body:some View {
        VStack {
            FridayPortrait(diameter:film ? 380 : 240,state:speaking ? .speaking : .idle,amplitude:speaking ? 0.9 : 0,
                           frequency:0.3,moving:film,lowPower:false,dispersing:false,velocity:.zero,stage:true)
                .accessibilityElement(children:.ignore).accessibilityLabel("Presence")
                 .accessibilityIdentifier(ready ? "presence.preview" : "presence.loading")
            if !film { Button(speaking ? "Reset" : "Change activity") { speaking.toggle() } }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(Color.black.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("ProjectionFirstFrame"))) { _ in ready = true }
        .task(id:ready) {
            guard ready,film else { return }
            let path = URL.documentsDirectory.appendingPathComponent("ProjectionProbe.txt")
            probe.begin()
            do {
                try await Task.sleep(for:.seconds(8))
                let report = probe.end()+"\n"+ProjectionCadence.shared.report()+"\n"
                try report.write(to:path,atomically:true,encoding:.utf8)
            } catch { _ = probe.end() }
        }
    }
}
#endif

#if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
struct RelaunchProbe:View {
    @State private var result = "Opening"
    var body:some View {
        Text(result).task {
            do { result = try verify() }
            catch { result = "Probe failed: "+error.localizedDescription }
        }
    }
    @MainActor private func verify() throws -> String {
        guard let raw = ProcessInfo.processInfo.environment["COMPASS_PROBE"], let uuid = UUID(uuidString:raw) else { throw CocoaError(.fileReadUnknown) }
        let folder = URL.applicationSupportDirectory.appending(path:"probe-"+uuid.uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let schema = Schema([CompassMemory.self,DailyRecord.self,CompassTask.self,TaskPlan.self,CompassGoal.self])
        let config = ModelConfiguration(schema:schema,url:folder.appending(path:"isolated.store"),cloudKitDatabase:.none)
        let store = try ModelContainer(for:schema,configurations:[config])
        let db = ModelContext(store)
        let prefs = UserDefaults.standard
        let key = "probe."+raw
        if ProcessInfo.processInfo.arguments.contains("-ProbeWrite") {
            db.insert(CompassMemory(title:ProfileInterview.name,content:"Synthetic"))
            db.insert(CompassMemory(title:"Preference",content:"Quiet"))
            db.insert(DailyRecord("Chat archive","Synthetic conversation",0))
            db.insert(DailyRecord("Expense","Fixture",120))
            db.insert(DailyRecord("Stress","Fixture",3))
            let point = BalancePoint(id:UUID(),account:uuid,name:"Test debt",kind:"Debt",category:"Test",cents:3000,basis:0,rate:0,payment:300,due:Date(),date:Date())
            db.insert(DailyRecord("Balance history",String(decoding:try JSONEncoder().encode(point),as:UTF8.self),point.cents))
            let draft = folder.appending(path:"test-draft")
            try DeviceEnvelope.save("Synthetic draft",to:draft)
            var setup = LifeInterview()
            setup.start(.quick)
            try setup.record(["name":"Synthetic"],status:.confirmed,source:"Fixture",approved:true)
            try DeviceEnvelope.save(setup,to:folder.appending(path:"setup"))
            // Damage only the test file. The authenticated mirror should survive launch.
            try Data("interrupted".utf8).write(to:draft,options:.atomic)
            db.insert(CompassGoal(title:"Fixture"))
            db.insert(CompassTask(id:uuid,title:"Fixture"))
            db.insert(TaskPlan(taskID:uuid,priority:2,repeatDays:7))
            try db.save()
            prefs.set(true,forKey:key)
            return "Probe saved"
        }
        let notes = try db.fetch(FetchDescriptor<CompassMemory>())
        let records = try db.fetch(FetchDescriptor<DailyRecord>())
        guard prefs.bool(forKey:key), notes.count == 2,
              notes.contains(where:{ $0.title == ProfileInterview.name && $0.content == "Synthetic" }),
              notes.contains(where:{ $0.content == "Quiet" }),
              records.contains(where:{ $0.category == "Chat archive" && $0.note == "Synthetic conversation" }),
              records.contains(where:{ $0.category == "Expense" && $0.amount == 120 }),
              try db.fetch(FetchDescriptor<CompassTask>()).first?.id == uuid,
              try db.fetch(FetchDescriptor<TaskPlan>()).first?.priority == 2,
              try db.fetchCount(FetchDescriptor<CompassGoal>()) == 1 else { throw CocoaError(.fileReadCorruptFile) }
        let draft = folder.appending(path:"test-draft")
        guard try DeviceEnvelope.load(String.self,from:draft) == "Synthetic draft",
              try DeviceEnvelope.load(LifeInterview.self,from:folder.appending(path:"setup"))?.next?.id == "work",
              try Data(contentsOf:draft) == Data(contentsOf:draft.appendingPathExtension("repair")),
              records.contains(where:{ $0.category == "Stress" && $0.amount == 3 }),
              let row = records.first(where:{ $0.category == "Balance history" }),
              try JSONDecoder().decode(BalancePoint.self,from:Data(row.note.utf8)).months == 10 else { throw CocoaError(.fileReadCorruptFile) }
        let undo = try TaskRemoval.delete(uuid,in:store)
        let empty = ModelContext(store)
        guard try empty.fetchCount(FetchDescriptor<CompassTask>()) == 0,
              try empty.fetchCount(FetchDescriptor<TaskPlan>()) == 0 else { throw CocoaError(.fileWriteUnknown) }
        try undo.restore(in:store)
        let fresh = ModelContext(store)
        guard let restored = try fresh.fetch(FetchDescriptor<CompassTask>()).first,
              let rule = try fresh.fetch(FetchDescriptor<TaskPlan>()).first,rule.repeatDays == 7,rule.priority == 2 else { throw CocoaError(.fileReadCorruptFile) }
        restored.title = "Edited"
        try TaskProgress.toggle(restored,context:fresh)
        guard restored.isComplete,try fresh.fetchCount(FetchDescriptor<CompassTask>()) == 2 else { throw CocoaError(.fileWriteUnknown) }
        try TaskProgress.toggle(restored,context:fresh)
        try TaskProgress.toggle(restored,context:fresh)
        guard try fresh.fetchCount(FetchDescriptor<CompassTask>()) == 2 else { throw CocoaError(.fileWriteUnknown) }
        prefs.removeObject(forKey:key)
        return "Probe restored"
    }
}
#endif

#if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
private struct SimulatorGuideHost:ViewModifier {
    @ViewBuilder func body(content:Content) -> some View {
        if ProcessInfo.processInfo.arguments.contains("-GuidedCheck") { content.modifier(VerificationHost()) }
        else { content }
    }
}
#endif
