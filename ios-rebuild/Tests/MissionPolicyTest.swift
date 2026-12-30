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
        print("PASS • 30 agent capability boundaries, verified readbacks, denial, recovery, dependencies, duplicate and recurrence policy")
    }
}
