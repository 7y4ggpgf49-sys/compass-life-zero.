import Foundation
@main enum ReminderLinkPolicyTest {
    typealias Policy = ReminderLinkPolicy
    static func main() throws {
        let id = UUID(), date = Date(timeIntervalSince1970:1_700_000_000)
        func pair(_ account:String,task:UUID = id,remote:String = "r") -> Policy.Endpoint {
            .init(task:task,reminder:remote,source:account,list:"l",taskTitle:"Compass",reminderTitle:"Reminders",taskDue:date,reminderDue:DateComponents(hour:10))
        }
        var policy = Policy()
        try policy.add(pair("a"),now:date)
        for bad in [pair("a"),pair("a",task:UUID()),pair("a",remote:"r2")] {
            do { try policy.add(bad,now:date); preconditionFailure() } catch { precondition(policy.links.count == 1) }
        }
        var link = policy.links[0]
        precondition(Policy.reconcile(link,endpoint:pair("a"),local:true,apple:false,allowed:true) == .completeReminder)
        precondition(Policy.reconcile(link,endpoint:pair("a"),local:false,apple:true,allowed:true) == .completeTask)
        precondition(Policy.reconcile(link,endpoint:pair("a"),local:true,apple:true,allowed:true) == .matched(true))
        precondition(Policy.reconcile(link,endpoint:pair("b"),local:false,apple:true,allowed:true) == .stop(.changed))
        precondition(Policy.reconcile(link,endpoint:nil,local:true,apple:false,allowed:true) == .stop(.missing))
        precondition(Policy.reconcile(link,endpoint:pair("a"),local:true,apple:false,allowed:false) == .stop(.restricted))
        link.completed = true
        precondition(Policy.reconcile(link,endpoint:pair("a"),local:false,apple:true,allowed:true) == .stop(.reopened))
        for _ in 1...5 { link.mark(.pending,now:date) }
        precondition(!link.ready(.distantFuture,manual:false) && link.ready(date,manual:true))
        policy.links[0] = link
        let bytes = try JSONEncoder().encode(policy)
        let restored = try JSONDecoder().decode(Policy.self,from:bytes)
        precondition(restored.valid && restored == policy)
        var corrupt = restored
        corrupt.links.append(link)
        precondition(!corrupt.valid)
        print("PASS • Reminder completion both ways, account isolation, revocation, duplicates, replay, deletion, reopening, retry bound and persistence")
    }
}
