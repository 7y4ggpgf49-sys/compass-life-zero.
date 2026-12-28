import Foundation

@main
enum FridayPlanningTest {
    static func main() {
        precondition(FridayPlanning.sequence("Queue tasks outline, then draft and then publish") == ["outline","draft","publish"])
        precondition(FridayPlanning.sequence("Create linked tasks A; B; C") == ["A","B","C"])
        precondition(FridayPlanning.sequence("Create linked tasks A then a") == [])
        precondition(FridayPlanning.sequence("Queue tasks A; B; C; D; E; F; G") == [])
        precondition(FridayPlanning.sequence("Queue tasks https://example.com then save") == [])
        precondition(FridayPlanning.sequence("Call Mom then type") == nil)
        precondition(FridayPlanning.validatedChain([" Title ", "Next"]) == ["Title", "Next"])
        precondition(FridayPlanning.validatedChain([" A ", "a"]).isEmpty)
        precondition(FridayPlanning.validatedChain(["A", String(repeating:"B",count:101)]).isEmpty)
        precondition(FridayPlanning.clip("😀a", units:1).isEmpty)
        precondition(FridayPlanning.clip("😀a", units:2) == "😀")
        precondition(FridayPlanning.digest(["abcde","long text","🧭"],units:13) == "abc\n\nlon\n\n🧭")
        print("Friday sequence validation and role handoff limits passed")
    }
}
