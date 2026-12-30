#if !PERSONAL_BUILD
import SwiftUI
import HealthKit
import SwiftData

@MainActor enum WatchWorkoutSync {
    static let key = "watch.workouts.enabled"
    static let status = "watch.workouts.status"
    static let cursor = DeviceEnvelope.file("watch-workout-anchor")
    static var enabled:Bool { UserDefaults.standard.bool(forKey:key) }
    private static let store = HKHealthStore()
    private static var busy = false
    private static var last = Date.distantPast
    private static var generation = UUID()
    private static var observer:HKObserverQuery?

    // The anchored query remains authoritative. An observer is only a wake-up
    // signal for an already authorized import, never a background entitlement.
    private static func observe(_ container:ModelContainer) {
        guard observer == nil,enabled,UIApplication.shared.applicationState == .active else { return }
        let token = generation
        let query = HKObserverQuery(sampleType:HKObjectType.workoutType(),predicate:nil) { _,completion,error in
            Task { @MainActor in
                defer { completion() }
                guard generation == token,enabled,error == nil else { return }
                last = .distantPast
                guard WristQuestions.unlocked,UIApplication.shared.applicationState == .active,
                      !FridayLivingLayer.conserve else { return }
                await refresh(container)
            }
        }
        observer = query
        store.execute(query)
    }
    static func stop() {
        generation = UUID()
        if let observer { store.stop(observer) }
        observer = nil
        UserDefaults.standard.set(false,forKey:key)
        UserDefaults.standard.set("Paused. Existing imports remain in Daily log.",forKey:status)
        RoutineRefresh.schedule()
    }
    static func allow(_ container:ModelContainer) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let token = generation
        do {
            try await store.requestAuthorization(toShare:[],read:[HKObjectType.workoutType()])
            guard token == generation else { return }
            UserDefaults.standard.set(true,forKey:key)
            RoutineRefresh.schedule()
            await refresh(container,force:true)
        } catch { UserDefaults.standard.set(error.localizedDescription,forKey:status) }
    }
    private struct Batch {
        let workouts:[HKWorkout]
        let deleted:[UUID]
        let next:HKQueryAnchor
    }
    private static func page(_ anchor:HKQueryAnchor?,since:Date) async throws -> Batch {
        let filter = HKQuery.predicateForSamples(withStart:since,end:nil,options:.strictStartDate)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKAnchoredObjectQuery(type:HKObjectType.workoutType(),predicate:filter,anchor:anchor,limit:100) { _,added,removed,newAnchor,error in
                if let error { continuation.resume(throwing:error); return }
                guard let newAnchor else { continuation.resume(throwing:CocoaError(.fileReadCorruptFile)); return }
                continuation.resume(returning:Batch(workouts:added as? [HKWorkout] ?? [],deleted:(removed ?? []).map(\.uuid),next:newAnchor))
            }
            store.execute(query)
        }
    }
    struct Progress:Codable {
        let since:Date
        let anchor:Data
        // Old checkpoints lack signatures. Never delete an unverified or edited log.
        var imports:[String:WristWorkoutSnapshot]?
    }
    static func refresh(_ container:ModelContainer,force:Bool = false) async {
        guard enabled,!busy,!Task.isCancelled,UIApplication.shared.isProtectedDataAvailable,
              Stability.Service.synchronization.enabled,Stability.Service.automation.enabled,
              HKHealthStore.isHealthDataAvailable() else { return }
        observe(container)
        guard force || Date().timeIntervalSince(last) >= 300 else { return }
        busy = true
        defer { busy = false }
        let token = generation
        last = Date()
        do {
            let saved = try DeviceEnvelope.load(Progress.self,from:cursor)
            let since = saved?.since ?? Date().addingTimeInterval(-30*86400)
            var anchor:HKQueryAnchor?
            if let saved { anchor = try NSKeyedUnarchiver.unarchivedObject(ofClass:HKQueryAnchor.self,from:saved.anchor) }
            var imports = saved?.imports ?? [:]
            var count = 0, removed = 0, overlap = 0,retained = 0
            for _ in 0..<4 {
                let page = try await page(anchor,since:since)
                guard token == generation, enabled, !Task.isCancelled, UIApplication.shared.isProtectedDataAvailable,
                      Stability.Service.synchronization.enabled,Stability.Service.automation.enabled else { return }
                let db = ModelContext(container)
                db.autosaveEnabled = false
                let rows = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Training (min)" }))
                var ids = Set(rows.compactMap(\.sourceID))
                let deleted = Set(page.deleted.map { "hk.workout." + $0.uuidString })
                let activeRows = rows.filter { !deleted.contains($0.sourceID ?? "") }
                let matched = Dictionary(grouping:rows.filter { deleted.contains($0.sourceID ?? "") },by:{ $0.sourceID ?? "" })
                for id in deleted {
                    defer { imports.removeValue(forKey:id) }
                    guard let existing = matched[id] else { continue }
                    guard existing.count == 1,let row = existing.first,
                          imports[id]?.matches(start:row.created,minutes:row.amount,note:row.note) == true else {
                        retained += existing.count
                        continue
                    }
                    db.delete(row)
                    removed += 1
                }
                var inserted = Set<String>()
                for workout in page.workouts {
                    let product = workout.sourceRevision.productType?.lowercased() ?? ""
                    let device = workout.device?.model?.lowercased() ?? ""
                    guard product.hasPrefix("watch") || device.contains("watch"),
                          workout.duration.isFinite, (1...86400).contains(workout.duration) else { continue }
                    let id = "hk.workout." + workout.uuid.uuidString
                    guard !deleted.contains(id),ids.insert(id).inserted else { continue }
                    let minutes = max(1,Int((workout.duration/60).rounded()))
                    let collision = activeRows.contains { row in
                        let source = row.sourceID ?? ""
                        if source.hasPrefix("apple-health:") { return Calendar.current.isDate(row.created,inSameDayAs:workout.startDate) }
                        return source.hasPrefix("watch:") && row.amount == minutes && abs(row.created.timeIntervalSince(workout.endDate)) < 600
                    }
                    if collision { overlap += 1; continue }
                    let name:String
                    switch workout.workoutActivityType {
                    case .running: name = "Run"
                    case .walking: name = "Walk"
                    case .cycling: name = "Cycling"
                    case .boxing: name = "Boxing"
                    case .traditionalStrengthTraining,.functionalStrengthTraining: name = "Strength"
                    case .swimming: name = "Swimming"
                    default: name = "Workout"
                    }
                    let row = DailyRecord("Training (min)","Apple Watch • " + name,minutes)
                    row.sourceID = id
                    row.created = workout.startDate
                    db.insert(row)
                    inserted.insert(id)
                    imports[id] = WristWorkoutSnapshot(start:row.created,minutes:minutes,note:row.note)
                    count += 1
                }
                if db.hasChanges {
                    try db.save()
                    let verify = ModelContext(container)
                    let savedRows = try verify.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Training (min)" }))
                    let affected = Dictionary(grouping:savedRows.filter { inserted.contains($0.sourceID ?? "") },by:{ $0.sourceID ?? "" })
                    for id in inserted {
                        guard let result = affected[id],result.count == 1,let copy = result.first,
                              imports[id]?.matches(start:copy.created,minutes:copy.amount,note:copy.note) == true else {
                            throw CocoaError(.fileWriteUnknown)
                        }
                    }
                }
                let bytes = try NSKeyedArchiver.archivedData(withRootObject:page.next,requiringSecureCoding:true)
                try DeviceEnvelope.save(Progress(since:since,anchor:bytes,imports:imports),to:cursor)
                anchor = page.next
                if page.workouts.count + page.deleted.count < 100 { break }
            }
            UserDefaults.standard.set("\(Date.now.formatted()) • \(count) imported, \(removed) removed, \(overlap) overlaps skipped, \(retained) changed or legacy entries retained for review. No changes can also mean read access was denied.",forKey:status)
        } catch { UserDefaults.standard.set("Workout sync will retry. " + error.localizedDescription,forKey:status) }
    }
}
struct WatchWorkoutPanel:View {
    @Environment(\.modelContext) private var db
    @AppStorage("watch.workouts.enabled") private var enabled = false
    @AppStorage("watch.workouts.status") private var status = ""
    var body:some View {
        Section("Watch workout sync") {
            if !Stability.Service.synchronization.enabled || !Stability.Service.automation.enabled {
                Text("Import paused by recovery settings.")
                if enabled { Button("Stop workout import") { WatchWorkoutSync.stop() } }
            } else if !HKHealthStore.isHealthDataAvailable() { Text("Health data is unavailable here.") }
            else if enabled {
                Button("Refresh workouts") { Task { await WatchWorkoutSync.refresh(db.container,force:true) } }
                Button("Pause import") { WatchWorkoutSync.stop() }
            } else {
                Button("Allow automatic workout import") { Task { await WatchWorkoutSync.allow(db.container) } }
            }
            Text("Reads Apple Watch workouts from Health starting with the last 30 days. Saves training minutes in Daily log, including encrypted local backups. Health deletions remove only verified, unchanged linked imports. Refresh runs when open and when iOS allows.").font(.caption)
            if !status.isEmpty { Text(status).font(.footnote) }
        }
    }
}
#endif
