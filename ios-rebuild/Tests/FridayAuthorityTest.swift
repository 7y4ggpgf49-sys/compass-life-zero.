import Foundation

@main
enum FridayAuthorityTest {
    static func main() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let create = SpokenAction.task("Read",now.addingTimeInterval(3600))
        let suite = UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        prefs.set(true,forKey:"friday.independent")
        precondition(FridayAuthority.read(prefs).permits([create]))
        prefs.set(true,forKey:"recovery.pause.automation")
        precondition(!FridayAuthority.read(prefs).permits([create]))
        var authority = FridayAuthority()
        precondition(!authority.permits([create]))
        authority.enabled = true
        precondition(authority.permits([create]))
        precondition(!authority.permits([create,.prioritize("Read")]))
        authority.edits = true
        precondition(authority.permits([create,.prioritize("Read")]))
        precondition(!authority.permits([create,.newGoal("Book")]))
        authority.projects = true
        authority.drafts = true
        let restricted: [SpokenAction] = [
            .record("Expense",100,"food"), .record("Water (oz)",8,""), .checkIn("Run"), .finish("Read"),
            .finishGoal("Book"), .journal("private"), .reminder("Call",now), .event("Call",now,30), .newHabit("Run"), .clarify("Unknown")
        ]
        for step in restricted { precondition(!authority.permits([create,step])) }
        precondition(!authority.permits([]))
        precondition(!authority.permits(Array(repeating:create,count:7)))
        let project = FridayAuthority.project("Build project Launch with outline then draft then review",now:now)!
        precondition(project.count == 9 && project.first == .newGoal("Launch"))
        precondition(project.last == .prerequisite("review","draft"))
        precondition(!authority.permits(project))
        authority.limit = 10
        precondition(authority.permits(project))
        precondition(FridayAuthority.project("Create project Demo with Foo then foo") == [])
        precondition(FridayAuthority.project("Create project Demo with Foo then https://example.org") == [])
        precondition(SpokenAction.parse("Rename task Taxes to Filing") == .rename("Taxes","Filing"))
        precondition(SpokenAction.parse("Lower priority of task Taxes") == .setPriority("Taxes",0))
        precondition(SpokenAction.parse("Save Studio draft Hello") == .draft("Hello"))
        precondition(SpokenAction.parse("follow up with Pat in 30 minutes",now:now) == .task("Awaiting reply • Pat",now.addingTimeInterval(1800)))
        precondition(VoiceJournal.batch("Rename task Taxes to Filing then prioritize it",now:now) == [.rename("Taxes","Filing"),.prioritize("Filing")])
        precondition(VoiceJournal.batch("Add goal Launch then add task Review then link it to goal Launch",now:now) == [.newGoal("Launch"),.task("Review",now.addingTimeInterval(3600)),.linkGoal("Review","Launch")])
        precondition(VoiceJournal.batch("Add task Review then make it depend on task Draft",now:now) == [.task("Review",now.addingTimeInterval(3600)),.prerequisite("Review","Draft")])
        precondition(VoiceJournal.batch("Create goal Publish then schedule meeting tomorrow at 1 PM",now:now) == [])
        let a = UUID(), b = UUID()
        let first = FridayDiagnostics.Work(id:a,title:"Outline",due:now.addingTimeInterval(3600),minutes:20,requires:[])
        let second = FridayDiagnostics.Work(id:b,title:"Draft",due:now.addingTimeInterval(600),minutes:30,requires:[a])
        let risks = FridayDiagnostics.risks([first,second],completed:[],now:now)
        precondition(risks.contains { $0.reason.contains("too late") })
        precondition(risks.contains { $0.reason.contains("exceeds") })
        precondition(FridayDiagnostics.risks([first],completed:[],now:now).isEmpty)
        let cycle = FridayDiagnostics.Work(id:a,title:"Outline",due:now,minutes:30,requires:[b])
        precondition(FridayDiagnostics.risks([cycle,second],completed:[],now:now).contains { $0.reason.contains("cycle") })
        precondition(FridayDiagnostics.risks([second],completed:[],now:now).contains { $0.reason.contains("Missing") })
        precondition(!FridayDiagnostics.risks([second],completed:[a],now:now).contains { $0.reason.contains("Missing") })
        precondition(FridayDiagnostics.budgetRisk(limit:10000,spent:6000,remainingBills:4500,day:15,days:30)?.reason.contains("unpaid") == true)
        precondition(FridayDiagnostics.budgetRisk(limit:10000,spent:6000,remainingBills:0,day:15,days:30)?.reason.contains("pace") == true)
        precondition(FridayDiagnostics.budgetRisk(limit:10000,spent:5000,remainingBills:0,day:3,days:30) == nil)
        precondition(FridayDiagnostics.budgetRisk(limit:0,spent:6000,remainingBills:4500,day:15,days:30) == nil)
        print("Friday independent scope, projects, task edits and risk checks passed")
    }
}
