import SwiftUI
import SwiftData
import UserNotifications
import os
import Darwin

// Every probe owns a temporary directory. No references to the production container.
enum StabilityProbe {
    static func roundTrip(count:Int) throws -> Double {
        let folder = FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:folder) }
        let schema = Schema([CompassTask.self,CompassMemory.self,CompassGoal.self])
        let config = ModelConfiguration(schema:schema,url:folder.appending(path:"test.store"),cloudKitDatabase:.none)
        let start = ProcessInfo.processInfo.systemUptime
        let id = UUID()
        try autoreleasepool {
            let store = try ModelContainer(for:schema,configurations:[config])
            let db = ModelContext(store)
            db.insert(CompassMemory(id:id,title:"Fixture",content:"Confirmed"))
            db.insert(CompassGoal(title:"Test"))
            for i in 0..<count { db.insert(CompassTask(title:"Test \(i)")) }
            try db.save()
            db.insert(CompassTask(title:"Uncommitted"))
            db.rollback()
        }
        try autoreleasepool {
            let store = try ModelContainer(for:schema,configurations:[config])
            let db = ModelContext(store)
            guard try db.fetchCount(FetchDescriptor<CompassTask>()) == count,
                  try db.fetchCount(FetchDescriptor<CompassGoal>()) == 1,
                  try db.fetch(FetchDescriptor<CompassMemory>()).first?.id == id else { throw CocoaError(.fileReadCorruptFile) }
        }
        return (ProcessInfo.processInfo.systemUptime-start)*1000
    }
    static func footprint() -> UInt64? {
        var info = task_vm_info_data_t()
        var size = mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/MemoryLayout<integer_t>.stride)
        let code = withUnsafeMutablePointer(to:&info) { ptr in
            ptr.withMemoryRebound(to:integer_t.self,capacity:Int(size)) {
                task_info(mach_task_self_,task_flavor_t(TASK_VM_INFO),$0,&size)
            }
        }
        return code == KERN_SUCCESS ? info.phys_footprint / 1048576 : nil
    }
}

@MainActor private final class FrameMeter:NSObject {
    private var link:CADisplayLink?
    var frames = 0
    private var last:TimeInterval?
    private(set) var maxGapMS = 0
    @objc private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        if let last { maxGapMS = max(maxGapMS,Int((now-last)*1000)) }
        last = now
        frames += 1
    }
    func start() {
        stop()
        let display = CADisplayLink(target:self,selector:#selector(tick))
        display.add(to:.main,forMode:.common)
        link = display
    }
    func stop() { link?.invalidate(); link = nil; frames = 0 }
}

struct StabilityDesk:View {
    var automatic = false
    var requestedDuration:Int? = nil
    @State private var started = false
    @State private var spacing = 3
    @ObservedObject private var log = Stability.shared
    @Environment(\.scenePhase) private var phase
    @State private var duration = 30
    @State private var job:Task<Void,Never>?
    @State private var metrics = ""
    @State private var status = ""
    @State private var revision = 0
    @State private var burst = 3
    @State private var notificationStatus = ""
    @State private var sending = false
    @State private var deliveryTask:Task<Void,Never>?
    @State private var localTask:Task<Void,Never>?
    @State private var selected = 15
    @Environment(\.orbitSession) private var companion
    @State private var rendering = false
    @State private var large = false
    @State private var failed = Set<String>()
    @State private var report = ""
    @State private var checking = false
    private let prefix = "compass.stability."
    private var export:String { (log.reports + log.measurements + log.runs).joined(separator:"\n\n") }
    var body:some View {
        List {
            Section("Recovery • pause optional services") {
                ForEach(Stability.Service.allCases,id:\.self) { service in
                    Toggle("Pause "+service.rawValue,isOn:Binding(get:{ !service.enabled },set:{ Stability.pause(service,$0); revision += 1 }))
                }.id(revision)
                Text("Two consecutive unclean foreground exits pause optional services. Force quitting can also leave a checkpoint. Unlock normally to access your records.").font(.caption)
            }
            Section("System checks") {
                Button("Quick • command routing and dialogue") { runChecks(["Friday"]) }.disabled(checking || job != nil)
                Button("Appearance and layout recovery") { runChecks(["Studio"]) }.disabled(checking || job != nil)
                Button("Test isolated mission recovery") { runChecks(["Missions"]) }.disabled(checking || job != nil)
                Button("Full • local automated checks") { runChecks(Set(VerificationCatalog.probes.keys)) }.disabled(checking || job != nil)
                if !failed.isEmpty { Button("Retest failed checks") { runChecks(failed) }.disabled(checking || job != nil) }
                if checking {
                    ProgressView("Running local checks")
                    Button("Cancel local checks",role:.destructive) { localTask?.cancel() }
                }
                if !report.isEmpty { Text(report).font(.caption) }
                NavigationLink("Live account checks") { LiveAccess() }
                NavigationLink("Storage integrity") { StorageAudit() }
                Text("Live providers, Apple permissions, Watch delivery and GPU performance require separate verification. Local checks send no requests.").font(.caption)
            }
            Section("Isolated storage and endurance") {
                Picker("Duration",selection:$duration) {
                    Text("Quick • 30 s").tag(30)
                    Text("Standard • 2 min").tag(120)
                    Text("Extended • 5 min").tag(300)
                    Text("Intensive • 15 min").tag(900)
                    Text("Endurance • 30 min").tag(1800)
                    Text("Lab • 24 hours").tag(86400)
                }.disabled(job != nil)
                if duration == 86400 {
                    Text("Foreground lab session. One isolated batch per minute. Screen lock, backgrounding, heat or memory pressure interrupts testing. Compass does not disable auto-lock.").font(.footnote)
                }
                Toggle("Larger dataset • 1,000 tasks",isOn:$large).disabled(job != nil)
                if let companion, Stability.Service.effects.enabled {
                    Toggle("Exercise Friday rendering",isOn:$rendering).disabled(job != nil)
                    if rendering && job != nil { GravityPreview(owner:companion) }
                }
                if job == nil && !checking {
                    if log.point.remaining > 0 {
                        if let run = log.point.exercise,run.resumable(on:log.point.build) {
                            Button("Resume remaining \(run.remaining) s of \(run.seconds) s") {
                                var continuing = run
                                if continuing.resume(on:log.point.build) {
                                    duration = run.seconds
                                    large = run.batch == 1000
                                    rendering = run.rendering
                                    start(continuing)
                                }
                            }
                            Text("Resumed storage checks are recorded separately from uninterrupted acceptance.").font(.caption)
                        } else {
                            Text("An earlier test cannot be attributed to this build. Start a new test to verify it.")
                        }
                        Button("End interrupted session",role:.destructive) {
                            log.finish("\(Date()) • Ended interrupted session • \(log.point.completed) cycles • \(log.point.remaining) s left")
                            log.checkpoint(nil)
                            status = "Session closed without a pass."
                        }
                    } else {
                        Button("Run storage test") {
                            if let run = StorageExercise(seconds:duration,build:log.point.build,batch:large ? 1000 : 32,rendering:rendering) { start(run) }
                        }
                    }
                }
                Text(status)
                Text(metrics).font(.caption.monospacedDigit())
                Text("Saves synthetic tasks, a goal and a memory, rolls back an edit and reopens the temporary database. Display callbacks measure refresh opportunities, not GPU throughput.").font(.caption)
            }
            Section("Workspace inventory") {
                Picker("Workspace",selection:$selected) {
                    ForEach(WorkspaceEntry.all) { item in Text(item.title).tag(item.id) }
                }
                Button("Check selected route") { check(selected) }
                Button("Check all registered routes") { check(nil) }
                Text("Checks index and guide coverage only. Test controls and rendering separately on iPhone.").font(.caption)
            }
            Section("Local test alerts") {
                Stepper("\(burst) test notifications",value:$burst,in:1...8).disabled(sending)
                Stepper("Every \(spacing) seconds",value:$spacing,in:2...60).disabled(sending)
                if sending {
                    Button("Cancel notification test",role:.destructive) { deliveryTask?.cancel() }
                } else {
                    Button("Schedule test alerts") {
                        sending = true
                        deliveryTask = Task { await notify(burst) }
                    }
                }
                Button("Check delivered diagnostics") {
                    Task {
                        let rows = await UNUserNotificationCenter.current().deliveredNotifications()
                        let count = rows.filter { $0.request.identifier.hasPrefix(prefix) }.count
                        notificationStatus = count == 0 ? "No matching alerts currently in Notification Center. Delivery unverified." : "\(count) found in Notification Center. Sound and haptics still need confirmation."
                        VerificationStore.shared.observe("notification.Delivered",count > 0 ? .pass : .blocked,"Currently delivered "+String(count))
                    }
                }
                Button("Remove test alerts") { cleanup(); notificationStatus = "Removal requested." }.disabled(sending)
                Text(notificationStatus)
            }
            Section("Device performance") {
                Text("Apple aggregates measurements over time, sometimes across versions. Hangs omit some shorter stalls. Buckets spanning a target are inconclusive.").font(.caption)
                if log.measurements.isEmpty { Text("No MetricKit performance intervals received.") }
                ForEach(log.measurements,id:\.self) { Text($0).font(.caption).textSelection(.enabled) }
            }
            Section("Crash and hang history") {
                Text("Apple may deliver MetricKit evidence later. Thermal codes 0 to 3 indicate nominal through critical.").font(.caption)
                if let latest = log.reports.first {
                    Button("Copy latest report") { UIPasteboard.general.string = latest }
                    Button("Copy all reports") { UIPasteboard.general.string = log.reports.joined(separator:"\n\n") }
                    Button("Copy repair request for Codex") { UIPasteboard.general.string = "Investigate these checkpoints and Apple diagnostics. Preserve all user data.\n"+export }
                } else { Text("No exit reports received.") }
                ForEach(log.reports,id:\.self) { Text($0).font(.caption).textSelection(.enabled) }
            }
            Section("Diagnostic history") {
                ShareLink("Export diagnostics and test results",item:export).disabled(export.isEmpty)
                ForEach(log.runs,id:\.self) { Text($0).font(.caption) }
            }
        }
        .safeAreaInset(edge:.bottom) {
            if job != nil { Button("Emergency stop",role:.destructive) { job?.cancel() }.buttonStyle(.borderedProminent).padding() }
        }
        .navigationTitle("Crash and stability")
        .task {
            if let requestedDuration,StorageExercise.durations.contains(requestedDuration) { duration = requestedDuration }
            await VerificationStore.shared.start()
            guard automatic,!started else { return }
            started = true
            guard !Task.isCancelled,phase == .active else { return }
            runChecks(Set(VerificationCatalog.probes.keys))
        }
        .onDisappear { stopTests() }
        .onChange(of:phase) { _,v in if v != .active { stopTests() } }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) { _ in stopTests() }
    }
    private func stopTests() {
        job?.cancel()
        deliveryTask?.cancel()
        localTask?.cancel()
    }
    private func runChecks(_ subset:Set<String>) {
        guard !checking,job == nil else { return }
        checking = true
        VerificationStore.shared.running = subset
        localTask = Task { @MainActor in
            defer {
                if Task.isCancelled { report = "Checks cancelled. Remaining tests unverified." }
                VerificationStore.shared.running = []
                checking = false
                localTask = nil
            }
            guard !Task.isCancelled else { return }
            var lines:[String] = []
            @MainActor func record(_ name:String,_ pass:Bool) {
                VerificationStore.shared.probe(name,pass ? .pass : .fail)
                if pass { failed.remove(name) } else { failed.insert(name) }
                lines.append(name + (pass ? " • automated check passed" : " • failed"))
            }
            if subset.contains("Friday") {
                let routes = FridayRegistry.entries.allSatisfy { FridayRegistry.resolve($0.summary) == .summary($0.area) }
                let sample = "Plan tomorrow with Friday"
                let first = FridayBubblePolicy.passage(sample,from:0,limit:10)
                let rest = FridayBubblePolicy.passage(sample,from:first.next ?? 0,limit:100)
                let name = MemoryRelevance.preference("Call me Sam")
                lines.append("Life Setup • isolated selection, extraction and resume")
                record("Friday",LifeInterview.diagnostic() && routes && first.value+rest.value == sample && name?.title == ProfileInterview.name)
            }
            if subset.contains("Missions") {
                await Task.yield()
                guard !Task.isCancelled else { return }
                if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue {
                    VerificationStore.shared.probe("Missions",.blocked,"Thermal pressure")
                    lines.append("Missions • blocked by thermal pressure")
                } else {
                    do { try MissionDiagnostic.check();record("Missions",true) }
                    catch { record("Missions",false) }
                }
            }
            if subset.contains("Studio") {
                do {
                    try StudioStore.checkRecovery()
                    record("Studio",StudioHistory.diagnostic())
                } catch { record("Studio",false) }
            }
            if subset.contains("Catalog") {
                let missing = WorkspaceEntry.all.filter { !FridayRegistry.validRoute($0) || WorkspaceKnowledge.guide($0.title)?.route != $0.id || WorkspacePaths.steps[$0.id] == nil || UIImage(systemName:$0.icon) == nil }
                record("Catalog",missing.isEmpty)
                if !missing.isEmpty { lines.append("Inspect workspace IDs "+missing.map { String($0.id) }.joined(separator:", ")) }
            }
            if subset.contains("Access") {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                guard !Task.isCancelled else { return }
                lines.append("Notifications • authorization code \(settings.authorizationStatus.rawValue), sound code \(settings.soundSetting.rawValue). Delivery untested.")
                record("Access",(AlertKind.allCases.compactMap(\.destination)+ReminderTopic.allCases.compactMap(\.destination)).allSatisfy { id in WorkspaceEntry.all.contains { $0.id == id } })
            }
            guard !Task.isCancelled else { return }
            if subset.contains("Storage") {
                guard ProcessInfo.processInfo.thermalState.rawValue < 2,os_proc_available_memory() > 134217728 else {
                    VerificationStore.shared.probe("Storage",.blocked,"Thermal or memory pressure")
                    lines.append("Storage • blocked by thermal or memory pressure")
                    report = lines.joined(separator:"\n")
                    log.finish("\(Date()) • "+report)
                    return
                }
                do {
                    let latency = try await Task.detached(priority:.utility) { try StabilityProbe.roundTrip(count:100) }.value
                    guard !Task.isCancelled else { return }
                    record("Storage",true)
                    lines.append("Temporary database reopen • \(Int(latency)) ms")
                } catch { record("Storage",false) }
            }
            report = lines.joined(separator:"\n")
            log.finish("\(Date()) • "+report)
        }
    }

    private func check(_ id:Int?) {
        let items = WorkspaceEntry.all.filter { id == nil || $0.id == id }
        let missing = items.filter { !FridayRegistry.validRoute($0) || WorkspaceKnowledge.guide($0.title)?.route != $0.id || WorkspacePaths.steps[$0.id] == nil || UIImage(systemName:$0.icon) == nil }
        log.finish("\(Date()) • \(items.count) routes • missing command mapping, index, guide or symbol: "+(missing.isEmpty ? "none" : missing.map(\.title).joined(separator:", ")))
    }
    private func cleanup() {
        let ids = (1...8).map { prefix+String($0) }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers:ids)
        center.removeDeliveredNotifications(withIdentifiers:ids)
    }
    private func notify(_ burst:Int) async {
        defer {
            if Task.isCancelled { cleanup(); notificationStatus = "Cancelled. Test alert removal requested." }
            sending = false
            deliveryTask = nil
        }
        guard !Task.isCancelled else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard AlertPolicy.authorized(settings.authorizationStatus.rawValue) else { notificationStatus = "Allow notifications in Settings."; return }
        let prefs = AlertHub.shared.archive.prefs
        for i in 1...burst {
            let time = Date().addingTimeInterval(Double(8+i*spacing))
            guard AlertPolicy.adjusted(time,prefs) == time else { notificationStatus = "Test overlaps quiet hours."; return }
        }
        let pending = await center.pendingNotificationRequests()
        guard pending.filter({!$0.identifier.hasPrefix(prefix)}).count + burst <= 60 else { notificationStatus = "Insufficient notification capacity."; return }
        cleanup()
        do {
            for i in 1...burst {
                try Task.checkCancellation()
                let body = UNMutableNotificationContent()
                body.title = "Compass diagnostic \(i)"
                if AlertHub.shared.archive.prefs.sound { body.sound = .default }
                try await center.add(UNNotificationRequest(identifier:prefix+String(i),content:body,trigger:UNTimeIntervalNotificationTrigger(timeInterval:Double(8+i*spacing),repeats:false)))
            }
            let queued = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }.count
            try Task.checkCancellation()
            guard queued == burst else { cleanup(); notificationStatus = "Queue mismatch. Test alerts removed."; return }
            VerificationStore.shared.observe("notification.Scheduled",.pass,"Verified pending requests "+String(queued))
            notificationStatus = "\(queued) queued • system sound \(settings.soundSetting == .enabled ? "enabled" : "unavailable"). Verify delivery manually."
        } catch { cleanup(); notificationStatus = "Scheduling failed. Test requests removed." }
    }
    private func start(_ initial:StorageExercise) {
        guard job == nil,phase == .active,initial.resumable(on:log.point.build) else { return }
        let countPerCycle = initial.batch
        metrics = ""
        job = Task { @MainActor in
            var run = initial
            let meter = FrameMeter()
            meter.start()
            defer { meter.stop(); job = nil }
            let process = ProcessInfo.processInfo
            let end = process.systemUptime+Double(run.remaining)
            var failed = false
            var result = "Finished"
            var sample = process.systemUptime, cpu = clock()
            log.checkpoint(run)
            while true {
                guard !Task.isCancelled,phase == .active else { result = "Interrupted"; break }
                if run.seconds >= 86400 && process.isLowPowerModeEnabled { result = "Stopped for Low Power Mode"; break }
                guard process.thermalState.rawValue < 2,os_proc_available_memory() > 128*1048576 else {
                    result = "Stopped for thermal or memory pressure"
                    break
                }
                do {
                    let latency = try await Task.detached(priority:.utility) { try StabilityProbe.roundTrip(count:countPerCycle) }.value
                    try Task.checkCancellation()
                    guard phase == .active else { result = "Interrupted"; break }
                    let remaining = max(0,Int(ceil(end-process.systemUptime)))
                    run.record(remaining:remaining,storeMS:Int(latency),gapMS:meter.maxGapMS,
                        memoryMB:StabilityProbe.footprint(),thermal:process.thermalState.rawValue)
                    log.checkpoint(run)
                    let elapsed = max(0.001,process.systemUptime-sample)
                    let usage = Double(clock()-cpu)/Double(CLOCKS_PER_SEC)/elapsed*100
                    let footprint = run.maxMemoryMB.map(String.init) ?? "unavailable"
                    metrics = "Peak memory \(footprint) MB • thermal \(run.peakThermal) • DB max \(run.maxStoreMS) ms • callback gap max \(run.maxGapMS) ms"
                    if elapsed >= 0.8 {
                        metrics += " • CPU \(Int(usage))% • display \(Int(Double(meter.frames)/elapsed)) Hz"
                        meter.frames = 0; sample = process.systemUptime; cpu = clock()
                    }
                    if run.maxGapMS >= 100 { metrics += " • review responsiveness" }
                    status = "\(remaining) s left • \(run.cycles) verified cycles • one worker"
                    if remaining == 0 { break }
                    try await Task.sleep(for:.seconds(min(run.interval,remaining)))
                } catch is CancellationError { result = "Interrupted"; break }
                catch { failed = true; result = "Storage probe failed"; break }
            }
            let outcome = run.result(completed:result == "Finished",failed:failed)
            status = "\(result) • \(run.seconds) s • \(run.cycles) cycles • \(run.resumes) resumes • \(outcome.rawValue)"
            log.finish("\(Date()) • build \(run.build) • \(status) • \(metrics)")
            VerificationStore.shared.observe(run.key,outcome,status+" • "+metrics)
            if run.remaining == 0 { log.checkpoint(nil) }
        }
    }
}
