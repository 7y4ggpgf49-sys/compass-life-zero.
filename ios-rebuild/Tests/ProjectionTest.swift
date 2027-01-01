import Foundation
@main enum ProjectionTest {
    static func main() {
        let base = CashProjection.Sample(income:300000,spending:100000)
        let rows = [base,base,.init(income:700000,spending:150000)]
        let option = CashProjection.compare(rows,days:90,bills:10000,reserve:0,cut:0,monthlyIncome:20000,monthlyCost:5000,upfront:50000,hoursPerWeek:5)!
        precondition(option.difference < 0 && option.hourlyBenefit! < 0)
        let later = CashProjection.compare(rows,days:180,bills:10000,reserve:0,cut:0,monthlyIncome:20000,monthlyCost:5000,upfront:50000,hoursPerWeek:0)!
        precondition(later.difference > 0 && later.hourlyBenefit == nil)
        precondition(CashProjection.compare(rows,days:90,bills:0,reserve:0,cut:0,monthlyIncome:-400000,monthlyCost:0,upfront:0,hoursPerWeek:0) == nil)
        precondition(CashProjection.compare(rows,days:90,bills:0,reserve:0,cut:Int.min,monthlyIncome:0,monthlyCost:0,upfront:0,hoursPerWeek:0) == nil)
        let result = CashProjection.project(rows,days:30,bills:30000,reserve:10000,cut:0)!
        precondition(result.guarded < result.typical && result.typical < result.strong)
        precondition(result.weeklyRoom > 0)
        let stressed = CashProjection.project(rows,days:30,bills:300000,reserve:0,cut:0)!
        precondition(stressed.guarded < 0 && stressed.weeklyRoom == 0)
        precondition(CashProjection.project([base],days:30,bills:0,reserve:0,cut:0) == nil)
        precondition(CashProjection.project(rows,days:30,bills:0,reserve:0,cut:40)!.typical > result.typical)
        print("Cash flow scenarios, missing periods and reserve checks passed")
    }
}
