import Foundation

enum CashProjection {
    struct Sample:Equatable {
        var income:Decimal = 0
        var spending:Decimal = 0
    }
    struct Range {
        let guarded,typical,strong,weeklyRoom:Decimal
    }
    // Use three complete months, without letting a single windfall set the baseline.
    static func project(_ samples:[Sample],days:Int,bills:Decimal,reserve:Decimal,cut:Int) -> Range? {
        guard samples.count == 3,(1...180).contains(days),bills >= 0,reserve >= 0,
              (0...40).contains(cut),samples.allSatisfy({ $0.income >= 0 && $0.spending >= 0 && $0.income+$0.spending > 0 }) else { return nil }
        let income = samples.map(\.income).sorted()
        let expense = samples.map(\.spending).sorted()
        let duration = Decimal(days)*12/365
        let factor = Decimal(100-cut)/100
        func balance(_ i:Int) -> Decimal {
            (income[i]-expense[2-i]*factor)*duration-bills
        }
        return Range(guarded:balance(0),typical:balance(1),strong:balance(2),
                     weeklyRoom:max(0,balance(0)-reserve)*7/Decimal(days))
    }
}

extension CashProjection {
    struct Alternative {
        let baseline,changed:Range
        let extraHours:Decimal
        var difference:Decimal { changed.typical-baseline.typical }
        var hourlyBenefit:Decimal? { extraHours > 0 ? difference/extraHours : nil }
    }
    static func compare(_ samples:[Sample],days:Int,bills:Decimal,reserve:Decimal,cut:Int,
                        monthlyIncome:Decimal,monthlyCost:Decimal,upfront:Decimal,hoursPerWeek:Int) -> Alternative? {
        guard (0...40).contains(cut),(0...168).contains(hoursPerWeek),[monthlyIncome,monthlyCost,upfront].allSatisfy({ !$0.isNaN && abs($0) <= 1_000_000_000 }),
              upfront >= 0, samples.allSatisfy({ $0.income+monthlyIncome >= 0 && $0.spending*Decimal(100-cut)/100+monthlyCost >= 0 }),
              let base = project(samples,days:days,bills:bills,reserve:reserve,cut:0),
              let scenario = project(samples,days:days,bills:bills,reserve:reserve,cut:cut) else { return nil }
        let impact = (monthlyIncome-monthlyCost)*Decimal(days)*12/365-upfront
        let room = max(0,scenario.guarded+impact-reserve)*7/Decimal(days)
        return Alternative(baseline:base,changed:Range(guarded:scenario.guarded+impact,typical:scenario.typical+impact,
            strong:scenario.strong+impact,weeklyRoom:room),extraHours:Decimal(hoursPerWeek)*Decimal(days)/7)
    }
}
