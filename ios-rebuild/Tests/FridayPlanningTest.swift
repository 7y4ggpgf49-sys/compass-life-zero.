import Foundation

@main
enum FridayPlanningTest {
    static func main() {
        precondition(FridayPlanning.sequence("Queue tasks outline, then draft and then publish") == ["outline","draft","publish"])
        precondition(FridayPlanning.sequence("Create linked tasks A; B; C") == ["A","B","C"])
        precondition(FridayPlanning.sequence("Create linked tasks A then a") == [])
        precondition(FridayPlanning.sequence("Queue tasks A; B; C; D; E; F; G")?.count == 7)
        precondition(FridayPlanning.sequence("Queue tasks https://example.com then save") == [])
        precondition(FridayPlanning.sequence("Call Mom then type") == nil)
        precondition(FridayPlanning.validatedChain([" Title ", "Next"]) == ["Title", "Next"])
        precondition(FridayPlanning.validatedChain([" A ", "a"]).isEmpty)
        precondition(FridayPlanning.validatedChain(["A", String(repeating:"B",count:101)]).isEmpty)
        precondition(FridayPlanning.clip("😀a", units:1).isEmpty)
        precondition(FridayPlanning.clip("😀a", units:2) == "😀")
        precondition(FridayPlanning.digest(["abcde","long text","🧭"],units:13) == "abc\n\nlon\n\n🧭")
        let notes = [("Pets", "My breakfast is late"), ("Preference: breakfast", "Oatmeal"), ("Food", "oatmeal"), ("Travel", "Rome")]
        precondition(MemoryRelevance.ranked(notes, for: "Breakfast oatmeal") == [1, 0])
        precondition(MemoryRelevance.preference("Call me Pat")?.title == "What should I call you?")
        precondition(MemoryRelevance.preference("Remember my name is Pat")?.title == "What should I call you?")
        precondition(MemoryRelevance.preference("Change my name to Alex")?.correcting == true)
        precondition(MemoryRelevance.preference("Call me 1234") == nil)
        precondition(MemoryRelevance.preference("Remember my breakfast is oatmeal")?.title == "Preference: breakfast")
        precondition(MemoryRelevance.preference("Change my breakfast to eggs")?.correcting == true)
        precondition(MemoryRelevance.preference("Correct memory: food = oatmeal")?.value == "oatmeal")
        precondition(MemoryRelevance.preference("Correct memory: invalid")?.title.isEmpty == true)
        precondition(MemoryRelevance.preference("What is my preference?") == nil)
        let rows = (0..<12).map { i in
            ["role": i % 2 == 0 ? "user" : "assistant", "content": i == 0 ? "Trip to Rome" : "Other message"]
        }
        precondition(CompassRequestPolicy.context(rows, question:"Rome?", limit:8) == Array(rows.prefix(2)) + Array(rows.suffix(6)))
        precondition(CompassRequestPolicy.context(rows, question:"Paris?", limit:8) == Array(rows.suffix(8)))
        precondition(CompassRequestPolicy.transient(NSError(domain:"CompassBackend",code:503)))
        precondition(!CompassRequestPolicy.transient(NSError(domain:"CompassBackend",code:401)))
        precondition(CompassRequestPolicy.transient(URLError(.timedOut) as NSError))
        precondition(CompassRequestPolicy.requestNeedsServer("Latest weather"))
        precondition(FridayStrategy.model(for:"Compare plans", catalog:["fast-8b","versatile-70b"]) == "versatile-70b")
        precondition(FridayStrategy.model(for:"Hello", catalog:["fast-8b","versatile-70b"]) == "fast-8b")
        precondition(FridayStrategy.estimatedMinutes("Email client", samples:[]) == 15)
        precondition(FridayStrategy.estimatedMinutes("Email client", samples:[("Client notes",45)]) == 45)
        let models = ["openai/gpt-oss-20b","openai/gpt-oss-120b"]
        precondition(FridayStrategy.model(for:"What is a planet?",catalog:models) == models[0])
        precondition(FridayStrategy.model(for:"Audit a budget",catalog:models) == models[1])
        precondition(FridayStrategy.model(for:"Hello",catalog:Array(models.reversed())) == models[0])
        let outage = NSError(domain:"CompassBackend",code:503)
        precondition(FridayStrategy.alternateModel(models[1],catalog:models,automatic:true,started:false,error:outage) == models[0])
        precondition(FridayStrategy.alternateModel(models[1],catalog:models,automatic:false,started:false,error:outage) == nil)
        precondition(FridayStrategy.alternateModel(models[1],catalog:models,automatic:true,started:true,error:outage) == nil)
        precondition(FridayStrategy.alternateModel(models[1],catalog:models,automatic:true,started:false,error:NSError(domain:"CompassBackend",code:429)) == nil)
        let work = "Draft weekly report Wednesday"
        let corrections = [("Draft weekly report Monday",40),("Draft weekly report Tuesday",45)]
        precondition(FridayStrategy.correctedMinutes(work,corrections:corrections,generalize:false) == nil)
        precondition(FridayStrategy.correctedMinutes(work,corrections:corrections,generalize:true) == 45)
        precondition(FridayStrategy.correctedMinutes(work,corrections:corrections + [(work,70)],generalize:true) == 70)
        precondition(FridayStrategy.correctedMinutes(work,corrections:corrections + [("Draft weekly report Friday",80)],generalize:true) == nil)
        precondition(FridayStrategy.correctedMinutes(work,corrections:[corrections[0],corrections[0]],generalize:true) == nil)
        let start = Date(timeIntervalSince1970:1000)
        let busy = [DateInterval(start:start.addingTimeInterval(300), duration:600)]
        precondition(FridayStrategy.slot(from:start,minutes:10,end:start.addingTimeInterval(1800),busy:busy)?.start == start.addingTimeInterval(900))
        precondition(FridayStrategy.slot(from:start,minutes:20,end:start.addingTimeInterval(1800),busy:busy) == nil)
        precondition(FridayStrategy.score(benefit:3, urgency:2, cost:2, risk:1, cautious:true) == 8)
        let prep = FridayAdvisor.Candidate(id:UUID(),title:"Outline",due:start.addingTimeInterval(3600),priority:1,requirements:[],minutes:10)
        let write = FridayAdvisor.Candidate(id:UUID(),title:"Draft",due:start.addingTimeInterval(900),priority:2,requirements:[prep.id],minutes:20)
        let plan = FridayAdvisor.schedule([write,prep],start:start,budget:35,pause:5,focus:"Draft",shortFirst:false)
        precondition(plan.timeline.map { $0.id } == [prep.id,write.id] && plan.remaining == 0 && plan.warnings.count == 1)
        precondition(FridayAdvisor.schedule([write],start:start,budget:35,pause:5,focus:"",shortFirst:true).timeline.isEmpty)
        let overlaps = busy + [DateInterval(start:start.addingTimeInterval(600),duration:600)]
        let protected = FridayAdvisor.schedule([write,prep],start:start,budget:60,pause:5,focus:"",shortFirst:false,busy:overlaps)
        precondition(protected.timeline.map(\.end) == [start.addingTimeInterval(1800),start.addingTimeInterval(3300)])
        precondition(protected.remaining == 5)
        let none = FridayAdvisor.schedule([write,prep],start:start,budget:20,pause:5,focus:"",shortFirst:false,busy:overlaps)
        precondition(none.timeline.isEmpty && none.remaining == 5 && none.warnings.count == 2)
        precondition(FridayAdvisor.schedule([],start:start,budget:Int.max,pause:0,focus:"",shortFirst:false).remaining == 0)
        precondition(FridayAdvisor.clauses("Review invoices then pay bills; check receipts") == ["Review invoices","pay bills","check receipts"])
        precondition(FridayAdvisor.matchesReply(sender:"Ann <a@test.com>",subject:"Re: Update",expected:"a@test.com",original:"Update"))
        precondition(!FridayAdvisor.matchesReply(sender:"bad@test.com",subject:"Re: Update",expected:"a@test.com",original:"Update"))
        print("Friday sequence validation and role handoff limits passed")
    }
}
