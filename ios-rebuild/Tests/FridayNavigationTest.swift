import Foundation
@main enum FridayNavigationTest {
    static func main() {
        precondition(FridayNavigation.tab("Hey Friday, open settings.") == 4)
        precondition(FridayNavigation.tab("switch to my planner") == 1)
        precondition(FridayNavigation.tab("open settings then delete") == nil)
        let matches = FridayNavigation.matches("blue car", entries:["car","user · blue car\n\nassistant · saved","car"])
        precondition(matches.count == 2 && matches.first?.contains("saved") == true)
        precondition(FridayNavigation.matches("the",entries:["the gold"]).isEmpty)
        precondition(FridayNavigation.diagnostics("let a = 1\n<<<<<<< branch").contains("line 2"))
        print("Tab routing, local history ranking and source diagnostics passed")
    }
}
