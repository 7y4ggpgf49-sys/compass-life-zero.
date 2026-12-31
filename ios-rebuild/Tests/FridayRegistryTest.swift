import Foundation

@main
enum FridayRegistryTest {
    static func main() throws {
        struct Page:Decodable { let route:Int?; let title:String }
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
        let index = try Data(contentsOf:root.appendingPathComponent("Sources/WorkspaceIndex.json"))
        let pages = try JSONDecoder().decode([String:Page].self,from:index)
        var all:[Int:String] = [:]
        for page in pages.values {
            if let id = page.route {
                precondition(all[id] == nil)
                all[id] = page.title
            }
        }
        for catalog in [all,all.filter { ![22,23].contains($0.key) }] {
            precondition(catalog.count == (catalog[22] == nil ? 65 : 67))
            for (id,name) in catalog {
                precondition(FridayRegistry.resolve("Open "+name,routes:catalog) == .destination(id),name)
                precondition(FridayRegistry.resolve("Pin "+name,routes:catalog) == .pin(id,true),name)
                precondition(FridayRegistry.resolve("Unpin this page",context:name,routes:catalog) == .pin(id,false),name)
            }
        }
        print("PASS • open, pin and unpin resolution for 65 Personal and 67 full workspace names")
        typealias Registry = FridayRegistry
        let routes = [35:"Adaptive schedule",64:"Storage audit"]
        precondition(Registry.resolve("pin this page",context:"Storage audit",routes:routes) == .pin(64,true))
        precondition(Registry.resolve("open adaptive schedule",routes:routes) == .destination(35))
        precondition(Registry.resolve("unpin storage audit",routes:routes) == .pin(64,false))
        precondition(Registry.resolve("pin adaptive schedule then pay",routes:routes) == nil)
        precondition(Registry.resolve("Hey Friday, what should I do next?") == .nextMove)
        precondition(Registry.resolve("Review my week") == .reviewTime(7))
        precondition(Registry.resolve("Review my last 30 days") == .reviewTime(30))
        precondition(Registry.resolve("review my week then send it") == nil)
        precondition(Set(Registry.entries.map(\.area)) == Set(Registry.Area.allCases))
        precondition(Set(Registry.entries.map(\.workspace)).count == 18)
        for area in Registry.entries {
            precondition(Registry.resolve(area.summary) == .summary(area.area))
            precondition(Registry.resolve("Summarize this page",context:area.title) == .summary(area.area))
            for command in Registry.quickCommands(for:area.title) {
                precondition(Registry.resolve(command,context:area.title) != nil, "Unbound command: \(command)")
            }
            let link = "Open compass://workspace/\(area.workspace)"
            precondition(Registry.resolve(link) == .destination(area.workspace))
        }
        guard case .help? = Registry.resolve("summarize this page") else { fatalError("Missing context must not be guessed") }
        precondition(Registry.resolve("Hey Friday, check focus totals.") == .secondary(.focus))
        precondition(Registry.resolve("pause timer") == .timer(true))
        precondition(Registry.resolve("resume routine Morning") == .routine("Morning",false))
        precondition(Registry.resolve("Find tasks matching Invoice") == .find(.tasks,"Invoice"))
        precondition(Registry.resolve("Save research note Run the test") == .capture(.research,"Run the test"))
        precondition(Registry.resolve("Pin this page",context:"Tasks") == .pin(15,true))
        precondition(Registry.pinList("4,5,6",id:5,adding:false) == "4,6")
        precondition(Registry.pinList("4,5,5",id:5,adding:true) == "4,5")
        precondition(Registry.calculate("15 percent of 80") == 12)
        precondition(Registry.calculate("60 divided by 4") == 15)
        precondition(Registry.calculate("100 / 0") == nil)
        precondition(Registry.calculate("nan + 1") == nil)
        precondition(Registry.workoutMinutes("15 minutes") == 15)
        precondition(Registry.workoutMinutes("15 minutes then approve") == nil)
        for unsafe in ["open compass://workspace/15?delete=1","open compass://workspace/-1","open compass://workspace/1/clear","confirm","delete all","send money","start timer"] {
            precondition(Registry.resolve(unsafe) == nil)
        }
        print("Friday registry covers 18 areas, contextual routing, safe workspace links and local operations.")
    }
}
