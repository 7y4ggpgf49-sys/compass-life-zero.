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
