import Foundation
@main enum LifeInterviewTest {
    static func main() throws {
        precondition(LifeInterview.diagnostic())
        var scoped = LifeInterview()
        precondition(!scoped.applicable("businessGoal") && !scoped.applicable("debtTotal"))
        try scoped.record(["business":"Yes","businessGoal":"Open shop","savingsGoal":"Training","savingsTarget":"500"],status:.confirmed,source:"Typed",approved:true)
        precondition(Set(LifeDraftFacts.choices("goal",in:scoped)) == ["Training","Open shop"])
        try scoped.record(["savingsGoal":"Car"],status:.confirmed,source:"Typed",approved:true)
        precondition(scoped.answers["savingsTarget"] == nil)
        scoped.undo()
        precondition(scoped.answers["savingsTarget"] != nil)
        try scoped.record(["business":"No"],status:.confirmed,source:"Typed",approved:true)
        precondition(!LifeDraftFacts.choices("goal",in:scoped).contains("Open shop"))
        precondition(Set(LifeSchema.fields.map(\.id)).count == LifeSchema.fields.count)
        var s = LifeInterview()
        s.start(.full)
        precondition(s.next?.id == "name")
        func invalid(_ values:[String:String],_ permission:Bool = true) {
            let old = s.answers
            do { try s.record(values,status:.confirmed,source:"Typed",approved:permission); fatalError("Accepted invalid edit") }
            catch { precondition(old == s.answers) }
        }
        invalid(["name":"A"],false)
        invalid(["name":" "]); invalid(["unknown":"value"]); invalid(["wage":"23"])
        invalid(["work":"No","days":"Monday"])
        invalid(["protein":"501"]);invalid(["income":"23.456"]);invalid(["wake":"17 PM"])
        invalid(["occasion":"Test","date":"2026-02-29"])
        let sentence = "I work Monday through Friday from 9 AM to 6 PM and earn $23 an hour."
        let values = LifeSchema.conversation(sentence)
        precondition(values.count == 4 && values["wage"] == "23" && values["income"] == nil)
        try s.record(values,status:.confirmed,source:"Voice",approved:true)
        let blocks = LifeBlock.proposed(s,work:true)
        precondition(blocks.count == 5 && blocks.first == LifeBlock(day:2,start:540,end:1080))
        precondition(blocks[0].overlaps(blocks[0]) && !blocks[0].overlaps(blocks[1]))
        try s.record(values,status:.confirmed,source:"Voice",approved:true)
        precondition(s.answers.count == 4)
        try s.record(["vehicle":"No","sleep":"10 PM to 6 AM"],status:.confirmed,source:"Typed",approved:true)
        precondition(!s.applicable("car") && LifeBlock.proposed(s,work:false).count == 14)
        try s.record(["protein":""],status:.declined,source:"Selection",approved:true)
        precondition(!s.included(LifeSchema.field("protein")!))
        s.remove("protein");s.undo();precondition(s.answers["protein"] == nil)
        let suite = UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        let f = LifeSchema.field("protein")!
        let change = LifePreferenceChange(before:nil,after:"125")
        do { try change.write(f,to:prefs,reverse:false,approved:false);fatalError() } catch LifeIssue.permission {}
        try change.write(f,to:prefs,reverse:false,approved:true)
        precondition(prefs.integer(forKey:"daily.protein") == 125)
        prefs.set(120,forKey:"daily.protein")
        do { try change.write(f,to:prefs,reverse:true,approved:true);fatalError() } catch LifeIssue.stale {}
        prefs.set(125,forKey:"daily.protein")
        try change.write(f,to:prefs,reverse:true,approved:true)
        precondition(prefs.object(forKey:"daily.protein") == nil)
        precondition(LifeSchema.voiceCommand(" Confirm. ") == "confirm")
        precondition(LifeSchema.voiceCommand("Do not confirm") != "confirm")
        precondition(LifeSchema.conversation("My new goal is a 10K") == ["goal":"a 10K"])
        precondition(LifeSchema.conversation("My protein target is 1000").isEmpty)
        try s.record(["bill":"Phone","cost":"10"],status:.confirmed,source:"Typed",approved:true)
        try s.record(["bill":"Internet"],status:.confirmed,source:"Typed",approved:true)
        precondition(s.answers["cost"] == nil)
        s.undo()
        precondition(s.answers["cost"]?.value == "10")
        try s.record(["tone":"warm","protein":"110"],status:.confirmed,source:"Typed",approved:true)
        precondition(s.stagePreference("protein",authorized:true,in:prefs) == nil)
        precondition(s.stagePreference("tone",authorized:false,in:prefs) == nil)
        let auto = s.stagePreference("tone",authorized:true,in:prefs)!
        try auto.write(LifeSchema.field("tone")!,to:prefs,reverse:false,approved:true)
        precondition(prefs.string(forKey:"friday.style.tone") == "warm")
        let budget = LifeSchema.field("limit")!
        let amount = LifePreferenceChange(before:nil,after:"456.78")
        try amount.write(budget,to:prefs,reverse:false,approved:true)
        precondition(prefs.integer(forKey:"compass.monthlyBudgetCents") == 45678)
        try amount.write(budget,to:prefs,reverse:true,approved:true)
        precondition(prefs.object(forKey:"compass.monthlyBudgetCents") == nil)
        precondition(LifeSchema.cents("10000001") == nil)
        precondition(LifeSchema.extract("My targets are 125 grams of protein and 90 ounces of water") == ["water":"90","protein":"125"])
        precondition(LifeSchema.extract("I take home $3450 per month and budget $3000") == ["income":"3450","limit":"3000"])
        precondition(LifeSchema.extract("I earn $3450 per month and budget $3000").isEmpty)
        let monthly = LifeSchema.extract("My Internet bill is $54.99 monthly due 2027-02-28")
        try s.record(monthly,status:.confirmed,source:"Voice",approved:true)
        try s.record(LifeSchema.extract("I want to walk 5 days a week"),status:.confirmed,source:"Typed",approved:true)
        let links = LifeCreation.proposed(s)
        precondition(links.count == 2 && links.first?.units == 5499 && links.last?.units == 5)
        s.pendingRecords = links
        let loaded = try JSONDecoder().decode(LifeInterview.self,from:JSONEncoder().encode(s))
        precondition(loaded.pendingRecords == links)
        try s.record(["habit":"Run"],status:.confirmed,source:"Typed",approved:true)
        precondition(s.answers["habitDays"] == nil)
        try s.record(["cost":"12"],status:.estimate,source:"Typed",approved:true)
        precondition(LifeCreation.proposed(s).isEmpty)
        s.draft = "Never export this"
        var copy = try s.portable()
        precondition(copy.pendingRecords == nil && copy.previous == nil && copy.settings.isEmpty && copy.draft.isEmpty && copy.answers == s.answers)
        precondition(copy.stagePreference("tone",authorized:true,in:prefs) == nil)
        copy.answers["unknown"] = copy.answers["tone"]
        do { _ = try copy.portable(); fatalError() } catch LifeIssue.invalid {}
        print("Life Setup validation, privacy, routing, planner and recovery checks passed")
    }
}
