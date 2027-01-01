import Foundation

@main enum PlanningOptionsTest {
    @MainActor static func main() throws {
        let suite = UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        let base = try PlanningOptions.read(prefs)
        var manual = base
        manual.reserved.append(.init(weekday:1,start:480,end:540))
        try manual.write(replacing:base,to:prefs)
        let existing = LifeBlock(day:1,start:480,end:540)
        let added = LifeBlock(day:1,start:540,end:600)
        var next = try PlanningOptions.read(prefs)
        do {
            _ = try next.add([added,LifeBlock(day:1,start:535,end:555)])
            fatalError("overlapping import")
        } catch PlanningOptions.Failure.overlap {}
        precondition(next == manual)
        let count = try next.add([existing,added,added])
        precondition(count == 1)
        try next.write(replacing:manual,to:prefs)
        var restored = try PlanningOptions.read(prefs)
        let again = try restored.add([existing,added])
        precondition(again == 0 && restored == next)
        do { try manual.write(replacing:manual,to:prefs); fatalError("stale overwrite") }
        catch PlanningOptions.Failure.stale {}
        var changed = next
        changed.reserved[1].start += 1
        do { try changed.undoImport(); fatalError("changed row deleted") }
        catch PlanningOptions.Failure.stale {}
        try restored.undoImport()
        precondition(restored == manual)
        try restored.write(replacing:next,to:prefs)
        let damaged = Data("truncated".utf8)
        prefs.set(damaged,forKey:PlanningOptions.key)
        do { try next.write(replacing:base,to:prefs); fatalError("overwrote corrupt preferences") }
        catch PlanningOptions.Failure.damaged {}
        precondition(prefs.data(forKey:PlanningOptions.key) == damaged)
        var s = LifeInterview()
        try s.record(["bill":"Internet","cost":"40","frequency":"Monthly","due":"2028-01-15"],status:.confirmed,source:"Typed",approved:true)
        let facts = LifeDraftFacts("bill",in:s)!
        precondition(facts.matches(" internet ") && !facts.matches("Insurance") && facts.frequency == "monthly" && facts.amount == "40")
        try s.record(["cost":"55"],status:.estimate,source:"Typed",approved:true)
        precondition(LifeDraftFacts("bill",in:s)?.amount == nil)
        s.answers["bill"]?.date = .distantPast
        precondition(LifeDraftFacts("bill",in:s) == nil)
        try s.record(["goal":"Walk","fitness":"Walk"],status:.confirmed,source:"Typed",approved:true)
        precondition(LifeDraftFacts.choices("goal",in:s) == ["Walk"])
        print("PASS • planner legacy load, overlap, stale writes, import replay, exact undo, corruption and subject-bound suggestions")
    }
}
