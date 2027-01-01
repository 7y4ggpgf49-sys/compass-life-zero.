import Foundation

extension CrewTool {
    var pulseScope:(days:Int,measures:[LifePulse.Measure])? {
        switch self {
        case .weeklyNutrition:return (7,[.water,.protein,.calories])
        case .weeklyRecovery:return (7,[.sleep])
        case .weeklyTraining:return (7,[.training])
        case .weeklyLearning:return (7,[.learning])
        case .monthlyCashFlow:return (30,[.income,.expense])
        case .weeklyWork:return (7,[.work])
        default:return nil
        }
    }
    func briefing(_ trends:[LifePulse.Trend]) -> String {
        guard let scope = pulseScope else { return "" }
        var lines = ["Last "+String(scope.days)+" complete days vs preceding period. Missing records are unknown."]
        for kind in scope.measures {
            guard let row = trends.first(where:{$0.kind == kind}) else {
                lines.append(kind.rawValue+" • no entries in either period")
                continue
            }
            let metric = kind.health ? "daily mean" : "total"
            lines.append(row.description+" • "+metric+" over "+String(row.recordedDays)+" logged days")
        }
        if self == .monthlyCashFlow,
           let income = trends.first(where:{$0.kind == .income})?.current,
           let expense = trends.first(where:{$0.kind == .expense})?.current {
            lines.append("Recorded net flow • "+LifePulse.Measure.income.format(income-expense)+". Excludes unlogged transactions.")
        }
        return lines.joined(separator:"\n")
    }
}

enum TeamBriefing:String,CaseIterable {
    case start = "Morning priorities",close = "Evening review",weekly = "Weekly performance"
    case month = "30-day goal and finance review",business = "Income and upcoming bills"
    case fitness = "Training and recovery",projects = "Project deadlines",career = "Career research and learning"
    case system = "System health",commitments = "Commitments"
    var steps:[(String,CrewTool)] {
        switch self {
        case .start:return [("executive",.taskPriorities),("secretary",.reminders),("productivity",.conflicts)]
        case .close:return [("habits",.habits),("productivity",.focus),("strategy",.milestones)]
        case .weekly:return [("productivity",.weeklyWork),("learning",.weeklyLearning),("fitness",.weeklyTraining),("strategy",.missed)]
        case .month:return [("strategy",.milestones),("finance",.monthlyCashFlow),("budget",.bills)]
        case .business:return [("finance",.income),("budget",.bills)]
        case .fitness:return [("fitness",.weeklyTraining),("sleep",.weeklyRecovery),("nutrition",.weeklyNutrition)]
        case .projects:return [("projects",.taskPriorities),("strategy",.milestones),("productivity",.conflicts)]
        case .career:return [("career",.research),("learning",.weeklyLearning)]
        case .system:return [("maintenance",.diagnostics),("connection",.connections),("security",.permissions)]
        case .commitments:return [("secretary",.commitments),("relationships",.reminders)]
        }
    }
    func missing(in book:CrewBook) -> [String] {
        steps.compactMap { id,tool in
            guard let r = book.role(id),book.allowed(r,tool) else { return id+" • "+tool.rawValue }
            return nil
        }
    }
}
