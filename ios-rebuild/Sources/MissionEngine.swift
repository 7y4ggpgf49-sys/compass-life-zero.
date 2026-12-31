import SwiftUI
import SwiftData
import UIKit

@MainActor enum CrewSources {
    static func read(_ tool:CrewTool,container:ModelContainer) throws -> String {
        let db = ModelContext(container)
        func report(_ area:FridayRegistry.Area,_ extra:Bool = false) throws -> String {
            try FridayRegistry.report(area,extra:extra,db:db)
        }
        switch tool {
        case .taskPriorities: return try LifePulse.priorities(db).summary
        case .weeklyNutrition,.weeklyRecovery,.weeklyTraining,.weeklyLearning,.monthlyCashFlow,.weeklyWork:
            guard let scope = tool.pulseScope else { throw CrewFault.invalid }
            let trends = try LifePulse.review(db,days:scope.days,only:scope.measures)
            return tool.briefing(trends)
        case .commitments:return try report(.tasks)
        case .conflicts:return try report(.tasks,true)
        case .milestones:return try report(.goals)
        case .missed:return try report(.goals,true)
        case .budget:return try report(.finances,true)
        case .spending:return try report(.finances)
        case .workouts:return try report(.workouts)
        case .wellness:return try report(.health)
        case .hydration:return try report(.health,true)
        case .records:return try report(.documents)
        case .research:return try report(.research,true)
        case .drafts:return try report(.studio)
        case .reminders:return try report(.reminders)
        case .alerts:return try report(.notifications)
        case .focus:return try report(.focus,true)
        case .permissions:return try report(.settings)
        case .workflows:return try report(.workflows)
        case .memory:return try report(.memory)
        case .habits:
            let habits = try db.fetch(FetchDescriptor<DailyHabit>(sortBy:[SortDescriptor(\.title)]))
            return FridayRegistry.list(habits.map{$0.title+" • "+String(Set($0.days).count)+" logged days"},empty:"No habits saved.")
        case .connections:
            let engine = ConnectionEngine.shared
            let rows = ConnectionAdapter.allCases.compactMap { service -> String? in
                guard let event = engine.latest(service) else { return nil }
                return service.title+" • "+event.when.formatted()+" • "+(event.passed ? "verified response" : event.failed ? "failed" : "unverified")
            }
            guard !rows.isEmpty else { throw CrewFault.unavailable }
            return rows.joined(separator:"\n")
        case .diagnostics:
            let desk = VerificationStore.shared
            guard !desk.items.isEmpty else { throw CrewFault.unavailable }
            let counts = desk.book.counts(desk.items.map(\.id))
            return "Recorded verification • \(counts[.fail,default:0]) failed, \(counts[.blocked,default:0]) blocked, \(counts[.retest,default:0]) retest. Crash and hang reports • \(Stability.shared.reports.count)"
        case .income,.sleep:
            let now = Date(), cal = Calendar.current
            let since = tool == .income ? cal.dateInterval(of:.month,for:now)?.start : cal.date(byAdding:.day,value:-6,to:cal.startOfDay(for:now))
            let key = tool == .income ? "Income" : "Sleep (min)"
            let start = since ?? now
            let rows = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == key && $0.created >= start && $0.created <= now }))
            guard !rows.isEmpty else { return "No "+key+" recorded in the selected period." }
            let total = rows.reduce(Decimal.zero){$0+Decimal($1.amount)}
            if tool == .income { return "Month to date • "+(total/100).formatted(.currency(code:"USD"))+" recorded income." }
            let days = Set(rows.map{cal.startOfDay(for:$0.created)}).count
            return "Last seven days • \(days) logged days, \(total) total minutes. Mean per logged day • \((total/Decimal(days)).formatted()) min."
        case .bills:
            let bills = try db.fetch(FetchDescriptor<CompassBill>(predicate:#Predicate { !$0.paid },sortBy:[SortDescriptor(\.due)]))
            return FridayRegistry.list(bills.map{$0.due.formatted()+" • "+(Decimal($0.cents)/100).formatted(.currency(code:"USD"))},empty:"No unpaid bills recorded.")
        }
    }
}

@MainActor final class MissionEngine:ObservableObject {
    static let shared = MissionEngine()
    @Published private(set) var book = CrewBook()
    @Published private(set) var loaded = false
    @Published var notice = ""
    @Published var opening = false
    @Published var draft = ""
    @Published var specialistDraft:CrewRole?
    @Published var selection = ""
    @Published var presentingReports = false
    @Published var activeAI:String?
    private var request:Task<Void,Never>?
    private var nonce = UUID()
    private var timer:Task<Void,Never>?
    private var executing = false
    private var session = UUID()
    @Published private(set) var reading:UUID?
    private var latch:String { "mission.emergency.stop" + (file.lastPathComponent.hasPrefix("CrewTest-") ? ".test" : "") }
    private var file:URL {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-FridayCheck") {
            let key = ProcessInfo.processInfo.environment["LIFE_TEST"].flatMap(UUID.init(uuidString:))?.uuidString ?? "default"
            return DeviceEnvelope.file("CrewTest-"+key)
        }
        #endif
        return DeviceEnvelope.file("MissionControl-v1")
    }
    func load() {
        guard !loaded else { return }
        do {
            var value = try DeviceEnvelope.load(CrewBook.self,from:file) ?? CrewBook()
            let before = value
            try value.recover(now:.now)
            if UserDefaults.standard.bool(forKey:latch) { value.stop = true }
            if value != before { try DeviceEnvelope.save(value,to:file) }
            book = value; loaded = true; notice = ""
        } catch { notice = "Mission storage unavailable. Unlock and reload. Existing records have been preserved." }
    }
    @discardableResult func change(_ mutate:(inout CrewBook)throws->Void) -> Bool {
        guard loaded else { notice = "Reload mission storage before making changes."; return false }
        var next = book
        do { try mutate(&next) } catch { notice = error.localizedDescription; return false }
        next.reconcileQueue(now:.now)
        guard next != book else { return true }
        do {
            next.marker = UUID()
            try DeviceEnvelope.save(next,to:file)
            guard let copy = try DeviceEnvelope.load(CrewBook.self,from:file),copy == next else { throw CrewFault.mismatch }
            book = next; notice = ""
            return true
        } catch {
            loaded = false; haltAI(); timer?.cancel()
            notice = "Write could not be verified. Execution stopped. Reload the saved checkpoint."
            return false
        }
    }
    func haltAI() { nonce = UUID(); request?.cancel(); request = nil; activeAI = nil }
    func stopAll(_ value:Bool) {
        haltAI(); timer?.cancel()
        if value { UserDefaults.standard.set(true,forKey:latch) }
        if change({ b in
            b.stop = value
            b.audit.append(.init(author:"User",text:value ? "Emergency stop" : "Reenabled. Paused jobs require review."))
            if value {
                for n in b.jobs.indices where !b.jobs[n].terminal && b.jobs[n].state != .approval {
                    b.jobs[n].mark(.paused,"Emergency stop",at:.now)
                }
            }
        }) && !value { UserDefaults.standard.removeObject(forKey:latch) }
    }
    func edit(_ id:UUID,_ update:(inout CrewJob)throws->Void) {
        change { b in
            guard let i = b.jobs.firstIndex(where:{$0.id == id}) else { throw CrewFault.invalid }
            try update(&b.jobs[i]); try b.validate(b.jobs[i])
        }
    }
    func approve(_ id:UUID) {
        change { b in
            guard let i = b.jobs.firstIndex(where:{$0.id == id}) else { throw CrewFault.invalid }
            try b.approve(i,now:.now)
        }
    }
    func opportunities(_ container:ModelContainer) {
        guard loaded,book.suggest,!book.stop,activeAI == nil else { return }
        let day = Calendar.current.startOfDay(for:Date())
        func propose(_ id:String,_ tool:CrewTool,_ why:String) {
            guard let role = book.role(id),book.allowed(role,tool),role.level == .managed,
                  !book.jobs.contains(where:{$0.reason == why && (!$0.terminal || ($0.ended ?? .distantPast) >= day)}) else { return }
            var job = CrewJob(objective:"Review "+tool.rawValue,team:[id],tools:[tool])
            job.reason = why
            change { b in try b.enqueue(job,now:.now); try? b.approve(0,now:.now,automatic:true) }
        }
        if let role = book.role("secretary"),role.level == .managed,book.allowed(role,.commitments) {
            let end = Date().addingTimeInterval(86400)
            var q = FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete && $0.dueDate <= end })
            q.fetchLimit = 1
            if (try? ModelContext(container).fetch(q).isEmpty) == false { propose("secretary",.commitments,"Unfinished deadline within 24 hours or overdue") }
        }
        if let role = book.role("connection"),role.level == .managed,book.allowed(role,.connections),
           ConnectionAdapter.allCases.contains(where:{ConnectionEngine.shared.latest($0)?.failed == true}) {
            propose("connection",.connections,"A recent connection check failed")
        }
        if let role = book.role("maintenance"),role.level == .managed,book.allowed(role,.diagnostics),
           VerificationStore.shared.book.history.values.contains(where:{$0.last?.status == .fail}) {
            propose("maintenance",.diagnostics,"Unresolved verification failure")
        }
    }
    var needsRefresh:Bool { loaded && book.background && !book.stop && book.jobs.contains{$0.state == .queued} }
    private var safe:Bool {
        loaded && !book.stop && Stability.Service.automation.enabled && !UserDefaults.standard.bool(forKey:latch) &&
        ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
    }
    func tick(_ container:ModelContainer,background:Bool = false,only:UUID? = nil) async {
        let startSession = session
        @MainActor func eligible() -> Bool {
            guard startSession == session,safe,!Task.isCancelled else { return false }
            if background { return book.background && UIApplication.shared.applicationState == .background }
            return UIApplication.shared.applicationState == .active
        }
        load()
        guard eligible(),!executing,
              only != nil || !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
        executing = true
        defer {
            executing = false
            reading = nil
            if !background { schedule(container) }
        }
        guard change({ $0.reconcileQueue(now:.now) }) else { return }
        if only == nil { opportunities(container) }
        var allocation = [String:Int]()
        for _ in 0..<min(8,max(1,book.runsPerWake)) {
            guard eligible(),let id = only ?? book.next(now:.now,allocation:allocation),
                  let i = book.jobs.firstIndex(where:{$0.id == id}),book.ready(book.jobs[i],now:.now) else { break }
            let job = book.jobs[i]
            do {
                let (r,tool) = try book.authorize(job,now:.now)
                guard book.hasBudget(r,allocation) else { break }
                for source in book.lineage(r) { allocation[source.id,default:0] += 1 }
                reading = id
                let generation = book.marker
                let destination = file
                // Read-only sources can safely repeat after a termination. Only the
                // authenticated result checkpoint advances this mission.
                var candidate = book
                candidate.jobs[i].mark(.running,"Reading "+tool.rawValue,at:.now)
                let start = ProcessInfo.processInfo.systemUptime
                let a = try CrewSources.read(tool,container:container)
                let b = try CrewSources.read(tool,container:container)
                guard !Task.isCancelled,a == b,!a.isEmpty else { throw CrewFault.changed }
                let elapsed = ProcessInfo.processInfo.systemUptime-start
                try candidate.completeStep(i,first:a,second:b,elapsed:elapsed,now:.now)
                candidate.marker = UUID()
                let snapshot = candidate
                do {
                    let commit = try await Task.detached(priority:.utility) {
                        try DeviceEnvelope.prepare(snapshot,to:destination)
                    }.value
                    // Any edit, revocation, scene change or expiration invalidates
                    // this result. Never replace a newer user edit with old reads.
                    guard eligible(),book.acceptsResult(for:job,generation:generation,now:.now) else { break }
                    try commit()
                    book = snapshot
                    notice = ""
                } catch {
                    guard book.marker == generation else { break }
                    loaded = false;haltAI();timer?.cancel()
                    notice = "Mission checkpoint unavailable. Reload the saved checkpoint before continuing."
                    break
                }
                if book.jobs.first(where:{$0.id == id})?.state == .blocked {
                    VerificationStore.shared.observe("crew."+r.id+"."+tool.rawValue,.blocked,"Conflicting snapshots")
                    continue
                }
                VerificationStore.shared.observe("crew."+r.id,.pass,"Local source readback")
                VerificationStore.shared.observe("crew."+r.id+"."+tool.rawValue,.pass,"Local source readback")
            } catch {
                let denied = error as? CrewFault == .forbidden
                change { $0.recordFailure(id,denied:denied,now:.now) }
                if job.team.indices.contains(job.findings.count) {
                    VerificationStore.shared.observe("crew."+job.team[job.findings.count],denied ? .blocked : .fail,"Local mission step")
                }
            }
        }
    }
    func schedule(_ container:ModelContainer) {
        guard !executing else { return }
        timer?.cancel()
        guard safe, UIApplication.shared.applicationState == .active,!ProcessInfo.processInfo.isLowPowerModeEnabled,
              let next = book.nextWake() else { return }
        let delay = max(2,min(86400,next.timeIntervalSinceNow))
        timer = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(delay)) } catch { return }
            guard let self,UIApplication.shared.applicationState == .active else { return }
            await self.tick(container)
        }
    }
    func inactive() { session = UUID(); timer?.cancel(); haltAI() }
    func ask(_ role:CrewRole,text:String,prompt:String,api:CompassBackend,brief:CrewBrief? = nil) {
        if let brief {
            guard brief.role == role,brief.prompt == prompt,brief.question == text,book.current(brief) else {
                notice = "The reviewed source or authority changed. Review again."; return
            }
        }
        guard safe,book.ai,book.enabled(role),book.role(role.id) == role,activeAI == nil,
              !UserDefaults.standard.bool(forKey:"compass.assistant.forceLocal"),api.isConfigured,
              api.status?.chatProvider == "Groq",prompt.utf16.count <= 2000 else {
            notice = "Enable agent AI and test Groq in Connections. Check local-only mode and message length."; return
        }
        let origin = api.connectionID, model = api.selectedModel
        guard change({ b in
            b.requests.removeAll{$0 < Date().addingTimeInterval(-86400)}
            guard b.requests.count < b.requestsPerDay else { throw CrewFault.forbidden }
            b.requests.append(.now)
            if let brief,let i = b.jobs.firstIndex(where:{$0.id == brief.mission}) {
                b.jobs[i].notes.append(.init(author:"You",text:text,source:"Request for "+role.name))
            } else { b.notes[role.id,default:[]].append(.init(author:"You",text:text)) }
        }) else { return }
        activeAI = role.id; let token = UUID(); nonce = token
        request = Task {
            defer { if token == nonce { activeAI = nil; request = nil } }
            do {
                guard model == api.selectedModel,origin == api.connectionID,safe,book.ai,book.enabled(role),book.role(role.id) == role,!Task.isCancelled else { return }
                if let brief,!book.current(brief) { return }
                let answer = try await api.ask(prompt,history:[],allowBackup:false,specialist:"Chief reviewer")
                try Task.checkCancellation()
                guard token == nonce,origin == api.connectionID,safe,book.ai,book.role(role.id) == role,book.enabled(role),!answer.isEmpty else { return }
                if let brief {
                    change { try $0.record(brief,answer:answer) }
                    return
                }
                change { $0.notes[role.id,default:[]].append(.init(author:role.name,text:String(answer.prefix(12000)),source:"AI advice • unverified")) }
            } catch { if nonce == token { notice = "Request interrupted or unavailable. No automatic resend. Review Connections." } }
        }
    }
}
