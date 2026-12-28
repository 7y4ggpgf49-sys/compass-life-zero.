import Foundation

@main enum VitalAnalysisTest {
    static func main() {
        let cal = Calendar(identifier:.gregorian)
        let date = cal.date(from:DateComponents(year:2026,month:5,day:5,hour:12))!
        let old = date.addingTimeInterval(-86400)
        let purchase = VitalAnalysis.Purchase(merchant:" Cafe ",cents:500,day:date)
        let prior = VitalAnalysis.Purchase(merchant:"cafe",cents:400,day:old)
        let flags = VitalAnalysis.flags([purchase,purchase,prior],since:date,minimum:100)
        precondition(flags.count == 1 && flags[0].reasons.count == 2 && flags[0].total == 1000)
        precondition(VitalAnalysis.flags([purchase],since:date,minimum:600).isEmpty)
        precondition(VitalAnalysis.target(current:2,desired:5,prior:1,possible:7) == 3)
        precondition(VitalAnalysis.target(current:2,desired:5,prior:4,possible:7) == 2)
        precondition(VitalAnalysis.pantry(["Egg","Egg","Rice"],stock:["egg":2],servings:2) == ["✓ Egg","Egg","Rice"])
        let next = VitalAnalysis.bestTime(date,now:old,occupied:[date],completed:[],duration:45,calendar:cal)
        precondition(next != date && cal.isDate(next,inSameDayAs:date))
        precondition(VitalAnalysis.bestTime(date,now:date,occupied:[date],completed:[],duration:45) == date)
        let ratings = Dictionary(uniqueKeysWithValues:(0..<6).map { (date.addingTimeInterval(Double($0)*86400),Double($0)) })
        precondition(VitalAnalysis.compare(ratings,ratings,split:3) != nil)
        precondition(VitalAnalysis.compare(ratings,ratings,split:2) == nil)
    }
}
