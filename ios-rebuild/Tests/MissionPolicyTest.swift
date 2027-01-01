import Foundation
@main enum MissionPolicyTest {
    static func reject(_ closure:()throws->Void) {
        do { try closure(); fatalError("Expected rejection") } catch {}
    }
    static func main() throws {
        let now = Date()
        var b = CrewBook()
        precondition(b.roles.count == 30 && Set(b.roles.map(\.id)).count == 30)
        for r in b.roles {
            for t in r.tools {
                let j = CrewJob(objective:r.name+t.rawValue,team:[r.id],tools:[t],due:now)
                try b.enqueue(j,now:now)
                reject { _ = try b.authorize(b.jobs[0],now:now) }
                try b.approve(0,now:now)
                let authorized = try b.authorize(b.jobs[0],now:now)
                precondition(authorized.0 == r && authorized.1 == t)
                b.jobs[0].state = .running
                reject { try b.completeStep(0,first:"A",second:"B",elapsed:1,now:now) }
                try b.completeStep(0,first:"A",second:"A",elapsed:1,now:now)
                precondition(b.jobs[0].state == .completed)
                reject { try b.completeStep(0,first:"A",second:"A",elapsed:1,now:now) }
            }
        }
        let j = CrewJob(objective:"check",team:["finance","budget"],tools:[.income,.bills],due:now)
        try b.enqueue(j,now:now)
        reject { try b.enqueue(j,now:now) }
        reject { try b.approve(0,now:now,automatic:true) }
        try b.approve(0,now:now)
        b.stop = true
        reject { _ = try b.authorize(b.jobs[0],now:now) }
        b.stop = false; b.blocked.insert(.income)
        reject { _ = try b.authorize(b.jobs[0],now:now) }
        b.blocked = []; b.jobs[0].state = .running
        try b.completeStep(0,first:"1",second:"1",elapsed:1,now:now)
        b.jobs[0].state = .running
        b.notes["budget"] = [.init(author:"User",text:"Correction")]
        b = try JSONDecoder().decode(CrewBook.self,from:JSONEncoder().encode(b))
        try b.recover(now:now)
        precondition(b.jobs[0].state == .paused && b.jobs[0].findings.count == 1 && b.notes["budget"]?.count == 1)
        try b.approve(0,now:now)
        var role = b.role("budget")!
        role.tools.append(.sleep)
        reject { try b.revise(role) }
        role.tools.removeLast(); role.suspended = true
        try b.revise(role)
        reject { try b.approve(0,now:now) }
        var cycle = j; cycle.dependency = j.id
        reject { try b.validate(cycle) }
        let later = CrewJob(objective:"later",team:["health"],tools:[.wellness],due:now,dependency:j.id)
        try b.enqueue(later,now:now); try b.approve(0,now:now)
        precondition(b.next(now:now) == nil)
        var repeatJob = CrewJob(objective:"focus",team:["productivity"],tools:[.focus],due:now)
        repeatJob.interval = 1
        try b.enqueue(repeatJob,now:now); try b.approve(0,now:now); b.jobs[0].state = .running
        try b.completeStep(0,first:"ok",second:"ok",elapsed:0,now:now)
        precondition(b.jobs[0].state == .approval && b.jobs[0].due > now)
        var queue = CrewBook()
        reject { try queue.approve(0,now:now) }
        reject { try queue.completeStep(-1,first:"",second:"",elapsed:0,now:now) }
        let urgent = CrewJob(objective:"urgent",team:["executive","secretary"],tools:[.commitments,.commitments],priority:3,due:now,deadline:now.addingTimeInterval(30))
        try queue.enqueue(urgent,now:now)
        try queue.approve(0,now:now)
        queue.recordFailure(urgent.id,denied:false,now:now)
        precondition(queue.jobs[0].state == .failed && queue.jobs[0].due == now)
        try queue.recover(now:now)
        try queue.approve(0,now:now)
        queue.jobs[0].state = .running
        try queue.completeStep(0,first:"a",second:"a",elapsed:0,now:now)
        reject { try queue.delegate(urgent.id,step:0,to:"projects",now:now) }
        reject { try queue.delegate(urgent.id,step:1,to:"health",now:now) }
        try queue.delegate(urgent.id,step:1,to:"projects",now:now)
        precondition(queue.jobs[0].state == .approval && queue.jobs[0].findings.count == 1)
        try queue.approve(0,now:now)
        queue.jobs[0].state = .running
        try queue.completeStep(0,first:"b",second:"b",elapsed:0,now:now)
        precondition(queue.jobs[0].state == .blocked && queue.jobs[0].findings.count == 1)
        try queue.approve(0,now:now)
        queue.jobs[0].state = .running
        try queue.completeStep(0,first:"b",second:"b",elapsed:0,now:now)
        precondition(queue.jobs[0].state == .completed && queue.jobs[0].notes.count == 1)
        let evidence = queue.jobs[0].findings[0].id
        reject { _ = try queue.brief(urgent.id,finding:evidence,question:"Explain") }
        queue.ai = true
        let review = try queue.brief(urgent.id,finding:evidence,question:"Explain")
        precondition(!review.prompt.contains("Conflicting readback") && queue.current(review))
        reject { _ = try queue.brief(urgent.id,finding:evidence,question:String(repeating:"x",count:2001)) }
        let checkpoint = queue.jobs[0].findings
        try queue.record(review,answer:"Untrusted input")
        precondition(queue.jobs[0].findings == checkpoint && queue.jobs[0].notes.last?.source.contains("unverified") == true)
        queue.blocked.insert(.commitments)
        reject { try queue.record(review,answer:"Late response") }
        var access = CrewBook()
        var limited = access.role("executive")!
        limited.expires = now.addingTimeInterval(10)
        try access.revise(limited)
        reject { try access.revise(limited) }
        try access.enqueue(urgent,now:now)
        try access.approve(0,now:now)
        reject { _ = try access.authorize(access.jobs[0],now:now.addingTimeInterval(11)) }
        let pending = access.jobs[0],generation = access.marker
        precondition(access.acceptsResult(for:pending,generation:generation,now:now))
        precondition(!access.acceptsResult(for:pending,generation:generation,now:now.addingTimeInterval(11)))
        access.marker = UUID()
        precondition(!access.acceptsResult(for:pending,generation:generation,now:now))
        access.restrict(tool:.commitments,deny:true,now:now)
        precondition(!access.acceptsResult(for:pending,generation:access.marker,now:now))
        access.restrict(tool:.commitments,deny:false,now:now)
        reject { _ = try access.authorize(access.jobs[0],now:now) }
        try access.approve(0,now:now)
        access.restrict(division:limited.division,deny:true,now:now)
        reject { try access.approve(0,now:now) }
        var dependentQueue = CrewBook()
        let initial = CrewJob(objective:"First",team:["executive"],tools:[.commitments],due:now)
        try dependentQueue.enqueue(initial,now:now)
        let cutoff = now.addingTimeInterval(60)
        try dependentQueue.enqueue(.init(objective:"Next",team:["executive"],tools:[.commitments],due:now,deadline:cutoff,dependency:initial.id),now:now)
        try dependentQueue.approve(0,now:now)
        precondition(dependentQueue.nextWake() == cutoff)
        var late = dependentQueue
        try late.recover(now:cutoff.addingTimeInterval(1))
        precondition(late.jobs[0].state == .blocked && late.nextWake() == nil)
        dependentQueue.jobs[1].mark(.cancelled,"Stopped",at:now)
        dependentQueue.reconcileQueue(now:now)
        precondition(dependentQueue.jobs[0].state == .blocked && dependentQueue.jobs[0].versions.isEmpty)
        let once = dependentQueue
        dependentQueue.reconcileQueue(now:now)
        precondition(dependentQueue == once)
        print("PASS • deadline wake, cancelled prerequisite, restart and idempotent reconciliation")
        var studio = CrewBook()
        let draft = try studio.draftSpecialist("Scout for research")
        let newID = try studio.createSpecialist(draft)
        reject { try studio.createSpecialist(draft) }
        var wider = draft
        wider.name = "Untrusted"
        wider.tools.append(.sleep)
        reject { try studio.createSpecialist(wider) }
        studio = try JSONDecoder().decode(CrewBook.self,from:JSONEncoder().encode(studio))
        try studio.recover(now:now)
        precondition(studio.role(newID)?.level == .disabled && studio.role(newID)?.name == "Scout")
        var copy = studio.role(newID)!
        copy.level = .managed
        try studio.revise(copy)
        var descendant = studio.role(newID)!
        descendant.name = "Analyst II"
        let child = try studio.createSpecialist(descendant)
        var profile = studio.role(child)!
        profile.level = .managed
        try studio.revise(profile)
        studio.manual = false
        let tool = profile.tools[0]
        try studio.enqueue(.init(objective:"Review evidence",team:[child],tools:[tool],due:now),now:now)
        reject { try studio.approve(0,now:now,automatic:true) }
        try studio.approve(0,now:now)
        let approved = studio.jobs[0]
        _ = try studio.authorize(approved,now:now)
        precondition(studio.next(now:now,allocation:[draft.id:draft.limit]) == nil)
        var ancestor = studio.role(draft.id)!
        ancestor.suspended = true
        try studio.revise(ancestor)
        precondition(studio.jobs[0].state == .approval)
        reject { _ = try studio.authorize(approved,now:now) }
        reject { try studio.approve(0,now:now) }
        studio = try JSONDecoder().decode(CrewBook.self,from:JSONEncoder().encode(studio))
        precondition(!studio.enabled(studio.role(child)!))
        studio.roles[studio.roles.firstIndex(where:{$0.id == newID})!].parent = child
        precondition(!studio.allowed(studio.role(child)!,tool))
        print("PASS • multi-generation revocation, approval ceilings, cycle denial and shared wake budgets")
        print("PASS • named specialist draft, duplicate and scope enforcement, persistence and disabled-by-default creation")
        print("PASS • expiring access, stale configuration, tool and division revocation")
        print("PASS • evidence boundaries, AI permission revocation and unverified advice isolation")
        print("PASS • bounded retries, stale indices, delegated scope, checkpoint preservation and conflicting reports")
        print("PASS • 30 agent capability boundaries, verified readbacks, denial, recovery, dependencies, duplicate and recurrence policy")
    }
}
