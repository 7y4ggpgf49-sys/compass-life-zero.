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
        let start = Date(timeIntervalSince1970:1000)
        let busy = [DateInterval(start:start.addingTimeInterval(300), duration:600)]
        precondition(FridayStrategy.slot(from:start,minutes:10,end:start.addingTimeInterval(1800),busy:busy)?.start == start.addingTimeInterval(900))
        precondition(FridayStrategy.slot(from:start,minutes:20,end:start.addingTimeInterval(1800),busy:busy) == nil)
        precondition(FridayStrategy.score(benefit:3, urgency:2, cost:2, risk:1, cautious:true) == 8)
        print("Friday sequence validation and role handoff limits passed")
    }
}
