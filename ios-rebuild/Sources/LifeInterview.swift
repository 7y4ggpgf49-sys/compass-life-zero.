import Foundation

enum LifeMode:String,Codable,CaseIterable {
    case full = "Complete life setup", quick = "Quick setup", area = "Individual workspace setup"
    case update = "Update existing information", daily = "Daily check-in", weekly = "Weekly review"
    case monthly = "Monthly life review", missing = "Fill missing information", voice = "Voice-only interview"
}
enum LifeAnswerFormat {
    case words, amount, date, time, range, integer(ClosedRange<Int>), choices([String],Bool)
    static var binary:Self { .choices(["Yes","No"],false) }
}
struct LifeField:Identifiable {
    let id,area,prompt:String
    let kind:LifeAnswerFormat
    let required:Bool
    let key:String?
    init(_ id:String,_ area:String,_ prompt:String,_ kind:LifeAnswerFormat = .words,_ required:Bool = false,_ key:String? = nil) {
        self.id = id; self.area = area; self.prompt = prompt; self.kind = kind; self.required = required; self.key = key
    }
    var hint:String {
        switch kind {
        case .amount: return "USD, for example 23.50"
        case .integer(let limits): return "\(limits.lowerBound)–\(limits.upperBound)"
        case .date: return "YYYY-MM-DD"
        case .time: return "HH:mm or 9 AM"
        case .range: return "09:00–18:00"
        case .choices(_,let many): return many ? "Select one or more" : "Choose one"
        case .words: return "Up to 500 characters"
        }
    }
    func parse(_ input:String) -> String? {
        let s = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !s.isEmpty, s.count <= 500 else { return nil }
        switch kind {
        case .words: return s
        case .integer(let r):
            guard let n = Int(s),r.contains(n) else { return nil }
            return String(n)
        case .amount:
            guard s.range(of:#"^\$?[0-9]{1,8}(?:\.[0-9]{1,2})?$"#,options:.regularExpression) != nil else { return nil }
            let value = s.replacingOccurrences(of:"$",with:"")
            guard let d = Decimal(string:value,locale:Locale(identifier:"en_US_POSIX")), d > 0 else { return nil }
            return NSDecimalNumber(decimal:d).stringValue
        case .date:
            let f = DateFormatter()
            f.locale = Locale(identifier:"en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
            guard let day = f.date(from:s), f.string(from:day) == s else { return nil }
            return s
        case .time:
            let t = s.lowercased().replacingOccurrences(of:" ",with:"")
            let suffix = t.hasSuffix("am") || t.hasSuffix("pm")
            let parts = (suffix ? String(t.dropLast(2)) : t).components(separatedBy:":")
            guard parts.count == 2 || (suffix && parts.count == 1),
                  parts[0].count <= 2, parts[0].allSatisfy(\.isNumber), let h = Int(parts[0]),
                  (suffix ? 1...12 : 0...23).contains(h) else { return nil }
            let m = parts.count == 2 ? parts[1] : "00"
            guard m.count == 2,m.allSatisfy(\.isNumber),let minutes = Int(m), (0...59).contains(minutes) else { return nil }
            return String(format:"%02d:%02d",suffix ? h%12 + (t.hasSuffix("pm") ? 12 : 0) : h,minutes)
        case .range:
            let times = s.lowercased().replacingOccurrences(of:" to ",with:"-").replacingOccurrences(of:"–",with:"-").components(separatedBy:"-")
            let clock = LifeField("","","",.time)
            guard times.count == 2,let a = clock.parse(times[0]),let b = clock.parse(times[1]), a != b else { return nil }
            return a + "–" + b
        case .choices(let options,let many):
            let parts = s.lowercased().replacingOccurrences(of:" and ",with:",").components(separatedBy:",").map{$0.trimmingCharacters(in:.whitespaces)}
            let matches = options.filter{parts.contains($0.lowercased())}
            guard matches.count == Set(parts).count, many || matches.count == 1 else { return nil }
            return matches.joined(separator:", ")
        }
    }
}
enum LifeSchema {
    static let days = ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"]
    static let fields:[LifeField] = [
        .init("name","Profile","What should I call you?",.words,true),
        .init("work","Employment","Do you currently work?",.binary),
        .init("job","Employment","What is your role?"),
        .init("days","Employment","Which days do you usually work?",.choices(days,true)),
        .init("shift","Employment","What time does your shift start and end?",.range),
        .init("wage","Finances","What is your hourly rate in USD?",.amount),
        .init("income","Finances","What monthly take-home amount would you use to plan?",.amount),
        .init("limit","Finances","What monthly spending limit would you like in USD?",.amount,false,"compass.monthlyBudgetCents"),
        .init("vehicle","Finances","Do you have a vehicle?",.binary),
        .init("car","Finances","What monthly vehicle costs do you expect?",.amount),
        .init("bill","Finances","Which recurring bill should we plan for?"),
        .init("cost","Finances","How much is that bill?",.amount),
        .init("due","Finances","When is its next due date?",.date),
        .init("frequency","Finances","How often is it due?",.choices(["Weekly","Biweekly","Monthly"],false)),
        .init("sleep","Sleep","When do you usually sleep and wake?",.range),
        .init("wake","Routines","When would you like to begin your day?",.time),
        .init("routine","Routines","What would make mornings easier?"),
        .init("water","Health","What is your daily water target in ounces?",.integer(1...500),false,"daily.water"),
        .init("energy","Health","How is your energy today, from 1 to 10?",.integer(1...10)),
        .init("protein","Nutrition","What is your daily protein target in grams?",.integer(1...500),false,"daily.protein"),
        .init("calories","Nutrition","What is your daily calorie target?",.integer(1...12000),false,"daily.energy"),
        .init("fitness","Fitness","What fitness goal should we work toward?"),
        .init("habit","Habits","Which habit are you building?"),
        .init("people","Relationships","Who is important to you?"),
        .init("occasion","Calendar","Which occasion should we plan for?"),
        .init("date","Calendar","When is the occasion?",.date),
        .init("priority","Productivity","What is your priority today?"),
        .init("goal","Goals","What longer-term goal matters most?",.words,true),
        .init("project","Projects","Which project needs attention?"),
        .init("memory","Memory","What would you like Friday to remember?"),
        .init("automation","Automation","Which repeated task would you like help with?"),
        .init("alerts","Notifications","Which reminders help you?"),
        .init("connections","Integrations","Which connections would you like help with?",.choices(["Calendar","Email","Health","Watch","Cloud","Bank"],true)),
        .init("sound","Notifications","Should local alerts request sound?",.binary),
        .init("haptics","Notifications","Use in-app feedback for alerts?",.binary),
        .init("chart","Health","Which health chart do you want to see first?",.choices(["Water (oz)","Protein (g)","Training (min)","Calories","Sleep (min)","Smoking (sessions)","Mood (1–10)"],false),false,"saved.HealthCoach.metric"),
        .init("motion","Appearance","Allow animations in Compass?",.binary,false,"compass.motion"),
        .init("money","Home","Show financial totals on Home?",.binary,false,"home.money"),
        .init("wellness","Home","Show wellness totals on Home?",.binary,false,"home.wellness"),
        .init("shortcuts","Home","Show quick actions on Home?",.binary,false,"home.shortcuts"),
        .init("tone","Friday","How should I sound?",.choices(["Natural","Warm","Direct","Professional"],false),false,"friday.style.tone"),
        .init("roam","Friday","Allow drag rotation in the dedicated Friday presentation?",.binary,false,"singularity.roam"),
        .init("size","Friday","What size should the Friday appearance preview use in points?",.integer(30...80),false,"singularity.diameter"),
        .init("curious","Friday","Should I ask curious follow-up questions?",.binary,false,"friday.style.curious"),
        .init("sleepTarget","Sleep","How many minutes of sleep are you aiming for daily?",.integer(1...1440),false,"daily.sleep"),
        .init("training","Fitness","What is your daily training target in minutes?",.integer(1...720),false,"daily.training"),
        .init("meals","Nutrition","How many meals should I plan per day?",.integer(2...6),false,"daily.meals"),
        .init("habitDays","Habits","How many days a week do you want to practice this habit?",.integer(1...7)),
        .init("casual","Friday","Allow occasional casual conversation?",.binary,false,"friday.initiative.casual"),
        .init("irish","Friday","Use subtle Irish phrasing?",.binary,false,"friday.style.irish"),
        .init("reviewGoals","Friday","Should Friday consider goals for local suggestions?",.binary,false,"friday.initiative.goals"),
        .init("week","Productivity","What would you change about this week?"),
        .init("expenses","Finances","What monthly spending do you expect, including bills, in USD?",.amount),
        .init("hasDebt","Finances","Do you want to include outstanding debt in planning?",.binary),
        .init("debtTotal","Finances","How much do you currently owe in total, in USD?",.amount),
        .init("debtMinimum","Finances","What combined minimum payment is due each month in USD?",.amount),
        .init("savingsGoal","Finances","What are you saving for?"),
        .init("savingsTarget","Finances","How much would you like saved for this goal in USD?",.amount),
        .init("savingsDate","Finances","When would you like to reach that savings goal?",.date),
        .init("commitment","Relationships","Which commitment do you want to protect time for?"),
        .init("educationGoal","Education","What would you like to learn next?"),
        .init("careerGoal","Career","What would you like your next career step to be?"),
        .init("business","Business","Are you working on a business?",.binary),
        .init("businessGoal","Business","Which business milestone matters most right now?"),
        .init("values","Preferences","When priorities conflict, what should come first?"),
        .init("month","Goals","What changed for you this month?")
    ]
    static func field(_ id:String) -> LifeField? { fields.first{$0.id == id} }
    static let parents = ["businessGoal":"business","debtTotal":"hasDebt","debtMinimum":"hasDebt","savingsTarget":"savingsGoal","savingsDate":"savingsGoal","habitDays":"habit","job":"work","days":"work","shift":"work","wage":"work","car":"vehicle","cost":"bill","due":"bill","frequency":"bill","date":"occasion"]
    static func cents(_ value:String) -> Int? {
        guard field("cost")?.parse(value) == value,let n = Decimal(string:value,locale:Locale(identifier:"en_US_POSIX")),n <= 10_000_000 else { return nil }
        return NSDecimalNumber(decimal:n*100).intValue
    }
    static func extract(_ input:String) -> [String:String] {
        guard input.count <= 500 else { return [:] }
        let formats:[(String,[String])] = [
            (#"^my (.+?) bill is (\$?[0-9.]+) (weekly|biweekly|monthly) (?:and )?due (\d{4}-\d{2}-\d{2})[.!]?$"#,["bill","cost","frequency","due"]),
            (#"^i take home (\$?[0-9.]+) (?:net |after tax )?(?:monthly|per month|a month) and (?:my budget is|budget) (\$?[0-9.]+)[.!]?$"#,["income","limit"]),
            (#"^i sleep from (.+?) to (.+?) and (?:wake|start my day) at (.+?)[.!]?$"#,["sleep","wake"]),
            (#"^my targets are (\d+) (?:g|grams) of protein and (\d+) (?:oz|ounces) of water[.!]?$"#,["protein","water"]),
            (#"^i want to (.+?) (\d) days (?:a|per) week[.!]?$"#,["habit","habitDays"])
        ]
        for (pattern,keys) in formats {
            guard let regex = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive),
                  let match = regex.firstMatch(in:input,range:NSRange(input.startIndex...,in:input)) else { continue }
            var items = (1..<match.numberOfRanges).map{ (input as NSString).substring(with:match.range(at:$0)) }
            if keys.first == "sleep" { items = [items[0]+"–"+items[1],items[2]] }
            var values = [String:String]()
            for (key,raw) in zip(keys,items) {
                guard let value = field(key)?.parse(raw) else { return [:] }
                values[key] = value
            }
            return values
        }
        let pattern = #"(?i)^\s*i work (\w+) (?:through|to) (\w+) from (.+?) to (.+?) and (?:i )?(?:earn|make) (\$?[\d.]+) (?:an hour|per hour|hourly)[.!]?\s*$"#
        guard let re = try? NSRegularExpression(pattern:pattern),let match = re.firstMatch(in:input,range:NSRange(input.startIndex...,in:input)) else { return [:] }
        func capture(_ i:Int) -> String { (input as NSString).substring(with:match.range(at:i)) }
        guard let a = days.firstIndex(of:capture(1).capitalized),let b = days.firstIndex(of:capture(2).capitalized),
              let shift = field("shift")?.parse(capture(3)+"–"+capture(4)),let wage = field("wage")?.parse(capture(5)) else { return [:] }
        let week = (0...((b-a+7)%7)).map{days[(a+$0)%7]}
        guard let selected = field("days")?.parse(week.joined(separator:",")) else { return [:] }
        return ["work":"Yes","days":selected,"shift":shift,"wage":wage]
    }
}

enum LifeDisposition:String,Codable { case confirmed, estimate, skipped, declined, inapplicable }
struct LifeAnswer:Codable,Equatable {
    let value:String
    let status:LifeDisposition
    let source:String
    var date = Date()
    var answered:Bool { status == .confirmed || status == .estimate }
}
enum LifeIssue:LocalizedError {
    case invalid, stale, permission
    var errorDescription:String? {
        switch self {
        case .invalid: return "I couldn't validate that answer. Check the format and try again."
        case .stale: return "The saved value changed. Reopen Life Setup to review it before making changes."
        case .permission: return "This action needs review and approval."
        }
    }
}
struct LifeInterview:Codable {
    var revision = UUID()
    var answers = [String:LifeAnswer]()
    var mode = LifeMode.full
    var area = ""
    var running = false
    var visited = Set<String>()
    var previous:[String:LifeAnswer]?
    var undoVisited = Set<String>()
    var draft = ""
    var draftID = ""
    var editing:String?
    var pendingRecords:[LifeCreation]?
    var settings = [String:LifePreferenceChange]()
    func applicable(_ id:String) -> Bool {
        guard let parent = LifeSchema.parents[id] else { return true }
        guard let answer = answers[parent],answer.answered else { return false }
        return parent == "savingsGoal" || parent == "habit" || parent == "bill" || parent == "occasion" || answer.value == "Yes"
    }
    func included(_ field:LifeField) -> Bool {
        applicable(field.id) && (field.required || ![LifeDisposition.declined,.inapplicable].contains(answers[field.id]?.status ?? .confirmed))
    }
    func outdated(_ field:LifeField,now:Date = .now) -> Bool {
        guard let answer = answers[field.id],answer.answered else { return false }
        let days = ["energy","priority"].contains(field.id) ? 1 : field.id == "week" || (mode == .weekly && ["habit","project"].contains(field.id)) ? 7 : field.id == "month" || (mode == .monthly && ["income","goal"].contains(field.id)) ? 30 : 90
        return (Calendar.current.dateComponents([.day],from:Calendar.current.startOfDay(for:answer.date),to:now).day ?? 0) >= days
    }
    var next:LifeField? {
        if let editing { return LifeSchema.field(editing) }
        guard running else { return nil }
        return LifeSchema.fields.first { f in
            let id = f.id
            guard applicable(id),!visited.contains(id) else { return false }
            let a = answers[id]
            if let a,!a.answered { return false }
            switch mode {
            case .quick: return ["name","work","goal","tone"].contains(id) && a == nil
            case .update: return a != nil
            case .area: return (f.area == area || (id == "work" && area == "Finances")) && (a == nil || outdated(f))
            case .daily: return ["priority","energy"].contains(id) && (a == nil || outdated(f))
            case .weekly: return ["week","habit","project"].contains(id) && (a == nil || outdated(f))
            case .monthly: return ["month","goal","income"].contains(id) && (a == nil || outdated(f))
            case .missing: return a == nil
            default: return a == nil || outdated(f)
            }
        }
    }
    mutating func start(_ choice:LifeMode,area:String = "") {
        mode = choice; self.area = area; running = true; visited = []; editing = nil
        draft = ""; draftID = ""; previous = nil
    }
    mutating func record(_ values:[String:String],status:LifeDisposition,source:String,approved:Bool) throws {
        guard approved,!values.isEmpty else { throw LifeIssue.permission }
        var candidate = self
        candidate.previous = answers; candidate.undoVisited = visited
        for (id,raw) in values {
            guard let field = LifeSchema.field(id) else { throw LifeIssue.invalid }
            var answer = LifeAnswer(value:"",status:status,source:source)
            if answer.answered {
                guard let parsed = field.parse(raw) else { throw LifeIssue.invalid }
                answer = LifeAnswer(value:parsed,status:status,source:source)
            }
            candidate.answers[id] = answer
            candidate.visited.insert(id)
        }
        guard values.keys.allSatisfy({candidate.applicable($0)}) else { throw LifeIssue.invalid }
        // A new parent must not silently inherit the old bill amount or occasion date.
        for id in ["bill","occasion","habit","savingsGoal"] where values[id] != nil && answers[id]?.value != candidate.answers[id]?.value {
            for (child,parent) in LifeSchema.parents where parent == id && values[child] == nil {
                candidate.answers[child] = nil
                candidate.visited.remove(child)
            }
        }
        candidate.editing = nil; candidate.draft = ""; candidate.draftID = ""
        self = candidate
    }
    mutating func undo() {
        guard let previous else { return }
        answers = previous; visited = undoVisited; self.previous = nil; editing = nil; draft = ""; draftID = ""
    }
    mutating func remove(_ id:String) {
        answers[id] = nil; previous = nil; visited.remove(id); draft = ""; draftID = ""
        if editing == id { editing = nil }
    }
}

// Store both sides before applying a reviewed preference. Crash recovery can
// distinguish "never applied" from "already applied" without replaying writes.
struct LifePreferenceChange:Codable {
    let before:String?
    let after:String
    static func read(_ field:LifeField,_ prefs:UserDefaults) -> String? {
        guard let key = field.key,prefs.object(forKey:key) != nil else { return nil }
        if field.id == "limit" { return NSDecimalNumber(decimal:Decimal(prefs.integer(forKey:key))/100).stringValue }
        if key.hasPrefix("daily.") { return String(prefs.integer(forKey:key)) }
        if field.id == "chart" { return prefs.string(forKey:key) }
        if field.id == "size" { return String(prefs.double(forKey:key)).replacingOccurrences(of:#"\.0$"#,with:"",options:.regularExpression) }
        if field.id == "tone" { return prefs.string(forKey:key)?.capitalized }
        return prefs.bool(forKey:key) ? "Yes" : "No"
    }
    func write(_ field:LifeField,to prefs:UserDefaults,reverse:Bool,approved:Bool) throws {
        guard approved,let key = field.key,LifeSchema.field(field.id)?.key == key,field.parse(after) == after else { throw LifeIssue.permission }
        let current = Self.read(field,prefs)
        let desired = reverse ? before : after
        if current == desired { return }
        guard current == (reverse ? after : before) else { throw LifeIssue.stale }
        if let desired {
            if field.id == "limit" {
                guard let cents = LifeSchema.cents(desired) ?? (reverse && desired == "0" ? 0 : nil) else { throw LifeIssue.invalid }
                prefs.set(cents,forKey:key)
            } else if key.hasPrefix("daily.") {
                guard let n = Int(desired) else { throw LifeIssue.invalid }
                prefs.set(n,forKey:key)
            } else if field.id == "chart" { prefs.set(desired,forKey:key) }
            else if field.id == "size",let diameter = Double(desired) { prefs.set(diameter,forKey:key) }
            else if field.id == "tone" { prefs.set(desired.lowercased(),forKey:key) }
            else { prefs.set(desired == "Yes",forKey:key) }
        } else { prefs.removeObject(forKey:key) }
        guard Self.read(field,prefs) == desired else { throw LifeIssue.stale }
    }
}

extension LifeSchema {
    static func voiceCommand(_ text:String) -> String {
        text.lowercased().trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:".!")))
    }
    static func conversation(_ text:String) -> [String:String] {
        let parsed = extract(text)
        if !parsed.isEmpty { return parsed }
        guard !text.contains("?") else { return [:] }
        let patterns = ["my water target is ":"water","my sleep target in minutes is ":"sleepTarget","my training target in minutes is ":"training","my monthly budget is ":"limit","my fitness goal is ":"fitness","my new job is ":"job","my new goal is ":"goal","my work schedule is ":"shift","my morning routine is ":"routine","my monthly take-home pay is ":"income","my protein target is ":"protein","my preferred tone is ":"tone"]
        for (prefix,key) in patterns where text.lowercased().hasPrefix(prefix) {
            let rest = String(text.dropFirst(prefix.count))
            guard let value = field(key)?.parse(rest) else { continue }
            var result = [key:value]
            if ["job","shift"].contains(key) { result["work"] = "Yes" }
            return result
        }
        return [:]
    }
}

struct LifeBlock:Hashable {
    let day,start,end:Int
    static func proposed(_ session:LifeInterview,work:Bool) -> [Self] {
        let facts = session.answers
        let id = work ? "shift" : "sleep"
        guard session.applicable(id),let span = facts[id],span.status == .confirmed,
              LifeSchema.field(id)?.parse(span.value) == span.value else { return [] }
        let times = span.value.components(separatedBy:"–").compactMap { t -> Int? in
            let parts = t.components(separatedBy:":").compactMap{Int($0)}
            guard parts.count == 2 else { return nil }
            return parts[0]*60+parts[1]
        }
        guard times.count == 2 else { return [] }
        let selected = facts["days"]?.value.components(separatedBy:", ") ?? []
        if work && (facts["days"]?.status != .confirmed || facts["work"]?.status != .confirmed) { return [] }
        var output = [Self]()
        for (i,name) in LifeSchema.days.enumerated() where !work || selected.contains(name) {
            let a = times[0], b = times[1]
            output.append(Self(day:i+1,start:a,end:b > a ? b : 1440))
            if b < a && b > 0 { output.append(Self(day:(i+1)%7+1,start:0,end:b)) }
        }
        return output
    }
    func overlaps(_ other:Self) -> Bool { day == other.day && start < other.end && end > other.start }
}

extension LifeInterview {
    static func diagnostic() -> Bool {
        do {
            var sample = LifeInterview()
            sample.start(.quick)
            try sample.record(["name":"Fixture"],status:.confirmed,source:"Voice",approved:true)
            let data = try JSONEncoder().encode(sample)
            var copy = try JSONDecoder().decode(Self.self,from:data)
            guard copy.next?.id == "work" else { return false }
            try copy.record(["work":"No"],status:.confirmed,source:"Selection",approved:true)
            guard !copy.applicable("shift") else { return false }
            copy.undo()
            return copy.next?.id == "work" && LifeSchema.extract("I work Monday through Friday from 9 AM to 6 PM and earn $23 an hour.")["shift"] == "09:00–18:00"
        } catch { return false }
    }
}

extension LifeInterview {
    /// Portable copies never transfer permission to change another device.
    func portable() throws -> Self {
        var result = self
        guard answers.count <= LifeSchema.fields.count,
              draftID.isEmpty || LifeSchema.field(draftID) != nil,
              area.isEmpty || LifeSchema.fields.contains(where:{$0.area == area}),
              visited.allSatisfy({LifeSchema.field($0) != nil}) else { throw LifeIssue.invalid }
        for (id,answer) in answers {
            guard let schema = LifeSchema.field(id), answer.source.count < 60,
                  answer.date.timeIntervalSinceReferenceDate.isFinite,
                  answer.answered ? schema.parse(answer.value) == answer.value : answer.value.isEmpty
            else { throw LifeIssue.invalid }
        }
        result.pendingRecords = nil
        result.settings = [:]; result.previous = nil; result.undoVisited = []
        result.draft = ""; result.draftID = ""; result.editing = nil
        result.revision = UUID()
        return result
    }

    static let lowRisk:Set<String> = ["motion","shortcuts","tone","curious","roam","size","chart"]
    mutating func stagePreference(_ id:String,authorized:Bool,in prefs:UserDefaults) -> LifePreferenceChange? {
        guard authorized,Self.lowRisk.contains(id),let f = LifeSchema.field(id),f.key != nil,
              let a = answers[id],a.status == .confirmed, f.parse(a.value) == a.value,
              settings[id] == nil,LifePreferenceChange.read(f,prefs) == nil else { return nil }
        let step = LifePreferenceChange(before:nil,after:a.value)
        settings[id] = step
        return step
    }
}

// Only local records created by the reviewed transaction can be undone.
struct LifeCreation:Codable,Identifiable,Equatable {
    enum Kind:String,Codable { case bill, habit }
    let id:UUID
    let kind:Kind
    let title:String
    let units:Int
    var due:Date?
    var frequency:String?
    var summary:String {
        guard let due,let frequency else { return title+" · "+String(units)+" days per week" }
        return title+" · "+(Decimal(units)/100).formatted(.currency(code:"USD"))+" · "+frequency+" · "+due.formatted(date:.abbreviated,time:.omitted)
    }
    static func proposed(_ session:LifeInterview) -> [Self] {
        func value(_ key:String) -> String? {
            return LifeDraftFacts.confirmed(key,in:session)
        }
        var result = [Self]()
        if let title = value("bill"),title.count <= 160,let raw = value("cost"),
           let units = LifeSchema.cents(raw),let day = value("due"),let frequency = value("frequency") {
            let f = DateFormatter()
            f.locale = Locale(identifier:"en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
            if let date = f.date(from:day) {
                result.append(Self(id:UUID(),kind:.bill,title:title,units:units,due:date,frequency:frequency.lowercased()))
            }
        }
        if let title = value("habit"),title.count <= 100,let n = value("habitDays"),let days = Int(n) {
            result.append(Self(id:UUID(),kind:.habit,title:title,units:days))
        }
        return result
    }
    func matches(_ other:Self) -> Bool {
        kind == other.kind && title == other.title && units == other.units && due == other.due && frequency == other.frequency
    }
}

/// Bind dependent values to one confirmed subject. A similar-looking title,
/// an estimate, or an expired interview response is not enough.
struct LifeDraftFacts {
    let title:String
    let amount:String?
    let frequency:String?
    let day:String?
    static func confirmed(_ key:String,in s:LifeInterview) -> String? {
        guard let field = LifeSchema.field(key),let a = s.answers[key],a.status == .confirmed,
              s.applicable(key),!s.outdated(field),field.parse(a.value) == a.value else { return nil }
        return a.value
    }
    static func choices(_ key:String,in s:LifeInterview) -> [String] {
        let keys = key == "goal" ? ["goal","fitness","careerGoal","educationGoal","businessGoal","savingsGoal"] : [key]
        var choices:[String] = []
        for id in keys {
            if let value = confirmed(id,in:s),!choices.contains(value) { choices.append(value) }
        }
        return choices
    }
    init?(_ key:String,in s:LifeInterview) {
        guard ["bill","occasion"].contains(key),let name = Self.confirmed(key,in:s) else { return nil }
        title = name
        amount = key == "bill" ? Self.confirmed("cost",in:s) : nil
        frequency = key == "bill" ? Self.confirmed("frequency",in:s)?.lowercased() : nil
        day = Self.confirmed(key == "bill" ? "due" : "date",in:s)
    }
    func matches(_ text:String) -> Bool {
        title.caseInsensitiveCompare(text.trimmingCharacters(in:.whitespacesAndNewlines)) == .orderedSame
    }
}
