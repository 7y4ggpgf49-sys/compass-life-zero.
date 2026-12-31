import Foundation
@main enum FridayNavigationTest {
    static func main() {
        for (index,name) in ["today","life","friday","missions","search"].enumerated() {
            let shortcut = FridayNavigation.tab("open "+name)!
            precondition(CompassDestination(rawValue:shortcut)?.primary == index)
            precondition(CompassDestination.restored(current:index,legacy:4) == index)
        }
        precondition(CompassDestination.restored(current:-1,legacy:3) == 4)
        precondition(CompassDestination(rawValue:FridayNavigation.tab("open inbox")!) == .inbox)
        precondition(FridayNavigation.tab("Hey Friday, open settings.") == 4)
        precondition(FridayNavigation.tab("switch to my planner") == 1)
        precondition(FridayNavigation.tab("open settings then delete") == nil)
        let chain = FridayNavigation.routeAndCommand("Friday, open Tasks, then add task Draft then prioritize it")
        precondition(chain?.0 == "open Tasks" && chain?.1 == "add task Draft then prioritize it")
        precondition(FridayNavigation.routeAndCommand("add task One then add task Two") == nil)
        let matches = FridayNavigation.matches("blue car", entries:["car","user · blue car\n\nassistant · saved","car"])
        precondition(matches.count == 2 && matches.first?.contains("saved") == true)
        precondition(FridayNavigation.matches("the",entries:["the gold"]).isEmpty)
        precondition(FridayNavigation.diagnostics("let a = 1\n<<<<<<< branch").contains("line 2"))
        precondition(FridayNavigation.uniquePins("68,15,15,22,68,invalid,1",allowed:[1,15,68]) == [68,15,1])
        precondition(FridayNavigation.mergingPins([68,15],into:"15,23,15,22,68",allowed:[68,15]) == "68,23,22,15")
        precondition(FridayNavigation.mergingPins([],into:"15,23,68",allowed:[68,15]) == "23")
        let suite = UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        let allowed:Set<Int> = [3,5,7]
        func visit(_ i:Int) { FridayNavigation.visit(i,allowed:allowed,in:prefs) }
        visit(3)
        precondition(prefs.string(forKey:"workspace.visits") == nil)
        prefs.set(true,forKey:"workspace.frequency")
        [3,5,7,5,3,3,99].forEach(visit)
        precondition(prefs.string(forKey:"workspace.recent") == nil)
        precondition(FridayNavigation.frequent(prefs.string(forKey:"workspace.visits")!,allowed:allowed) == [3,5])
        prefs.set(true,forKey:"workspace.track")
        for _ in 0..<50 { visit(3);visit(5) }
        precondition(prefs.string(forKey:"workspace.recent") == "5,3")
        precondition(prefs.string(forKey:"workspace.visits")!.split(separator:",").count == 40)
        print("Tab routing, local history ranking and source diagnostics passed")
    }
}
