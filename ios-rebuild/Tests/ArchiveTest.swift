import Foundation
import SwiftData

@main struct ImportChecks {
    @MainActor static func main() throws {
        let fixture = try Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))
        let archive = try CompassArchive.open(fixture,password:"synthetic-only-π")
        precondition(archive.compass?.memories?.first?.text == "Café")
        let container = try ModelContainer(for:CompassTask.self,CompassGoal.self,CompassMemory.self,configurations:ModelConfiguration(isStoredInMemoryOnly:true))
        let first = try archive.insert(into:container)
        let second = try archive.insert(into:container)
        precondition(first == 3 && second == 0)
        print("Imported three records. Repeat import skipped all three.")
    }
}
