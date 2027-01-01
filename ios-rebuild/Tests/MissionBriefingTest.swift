import Foundation
@main enum MissionBriefingTest {
    static func main() {
        let rows:[LifePulse.Trend] = [
            .init(kind:.water,current:70,prior:nil,recordedDays:4,reached:3,daily:[:]),
            .init(kind:.income,current:9200,prior:nil,recordedDays:1,reached:nil,daily:[:]),
            .init(kind:.expense,current:4000,prior:500,recordedDays:2,reached:nil,daily:[:])
        ]
        let nutrition = CrewTool.weeklyNutrition.briefing(rows)
        precondition(nutrition.contains("3 of 4") && nutrition.contains("Protein (g) • no entries") && !nutrition.contains("Income"))
        let flow = CrewTool.monthlyCashFlow.briefing(rows)
        precondition(flow.contains(LifePulse.Measure.income.format(5200)) && !flow.contains("Water"))
        precondition(!CrewTool.monthlyCashFlow.briefing(Array(rows.prefix(2))).contains("net flow"))
        for tool in CrewTool.allCases where tool.pulseScope != nil {
            precondition(CrewRole.catalog.contains(where:{$0.tools.contains(tool)}))
            precondition(!tool.briefing([]).isEmpty)
        }
        for template in TeamBriefing.allCases {
            var book = CrewBook()
            precondition(template.missing(in:book).isEmpty)
            precondition(Set(template.steps.map{$0.0}).count == template.steps.count)
            book.blocked.insert(template.steps[0].1)
            precondition(!template.missing(in:book).isEmpty)
        }
        print("PASS • scoped briefing reads, logged-day attribution, missing income and expense guards")
    }
}
