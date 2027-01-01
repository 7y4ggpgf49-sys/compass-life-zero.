import Foundation
import SwiftData

@main struct ImportChecks {
    @MainActor static func main() throws {
        let fixture = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
        let archive = try CompassArchive.open(fixture,password:"synthetic-only-π")
        precondition(archive.compass?.memories?.first?.text == "Café")
        let container = try ModelContainer(for:CompassTask.self,CompassGoal.self,CompassMemory.self,configurations:ModelConfiguration(isStoredInMemoryOnly:true))
        precondition((try? CompassArchive.open(fixture,password:"incorrect")) == nil)
        var object = try JSONSerialization.jsonObject(with:fixture) as! [String:Any]
        var ciphertext = Data(base64Encoded:object["data"] as! String)!
        ciphertext[0] ^= 1
        object["data"] = ciphertext.base64EncodedString()
        let altered = try JSONSerialization.data(withJSONObject:object)
        precondition((try? CompassArchive.open(altered,password:"synthetic-only-π")) == nil)
        let goal = archive.goals[0]
        precondition(goal.nativeCounts?.achieved == 1)
        let fraction = CompassArchive.Goal(id:goal.id,title:"test",progress:0.5,target:3,date:nil)
        precondition(fraction.nativeCounts == nil)
        let duplicate = CompassArchive(v:1,logs:nil,bills:nil,chat:nil,tasks:archive.tasks + archive.tasks,goals:[],compass:nil)
        precondition((try? duplicate.insert(into:container)) == nil)
        let failed = try? archive.insert(into:container,beforeSave:{ _,_,_ in throw CocoaError(.fileReadCorruptFile) })
        let count = try ModelContext(container).fetchCount(FetchDescriptor<CompassTask>())
        precondition(failed == nil && count == 0)
        let first = try archive.insert(into:container,beforeSave:{ _,goals,notes in
            precondition(goals.count == 1 && notes.count == 1)
            return 0
        })
        let second = try archive.insert(into:container)
        precondition(first == 3 && second == 0)
        print("Imported three records. Repeat import skipped all three.")
    }
}
