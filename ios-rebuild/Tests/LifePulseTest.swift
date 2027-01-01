import Foundation

@main enum PulseTests {
    static func main() {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = TimeZone(identifier:"America/New_York")!
        let now = cal.date(from:DateComponents(year:2026,month:3,day:10,hour:12))!
        let goal = UUID()
        let early = UUID(),late = UUID(), other = UUID()
        func item(_ id:UUID,_ due:Double,_ links:[UUID],_ done:Bool=false) -> LifePulse.Item {
            .init(id:id,title:"Sample",due:now.addingTimeInterval(due),priority:1,done:done,requires:links,goal:goal)
        }
        let first = item(early,-60,[late]), gate = item(late,3600,[]),third = item(other,90,[])
        let result = LifePulse.focus([first,third,gate],now:now)
        precondition(result.next?.id == late && result.unlocked == 1 && result.blocked == 1 && result.overdue == 1)
        precondition(result.goalProgress?.total == 3)
        let after = LifePulse.focus([first,third,item(late,3600,[],true)],now:now)
        precondition(after.next?.id == early && after.goalProgress?.done == 1 && after.unlocked == 0)
        precondition(LifePulse.focus([first],now:now).invalid == 1)
        precondition(LifePulse.focus([first,gate,gate],now:now).next == nil)
        precondition(LifePulse.focus([first,item(late,20,[early])],now:now).next == nil)
        precondition(LifePulse.focus([item(early,0,[late,other]),third,gate],now:now).unlocked == 0)
        let middle = UUID()
        precondition(LifePulse.focus([item(early,-1,[middle]),item(middle,999,[late]),gate,third],now:now).next?.id == late)
        func row(_ kind:LifePulse.Measure,_ day:Int,_ value:Int) -> LifePulse.Sample {
            .init(kind:kind,date:cal.date(byAdding:.day,value:day,to:cal.startOfDay(for:now))!,value:value)
        }
        let data = [row(.water,-7,10),row(.water,-7,5),row(.water,-1,25),row(.water,-14,100),
                    row(.income,-15,600),row(.expense,-8,40),row(.expense,-7,150),row(.expense,-1,35),
                    row(.water,0,9),row(.water,2,66),row(.protein,-1,-1),row(.work,-9,15)]
        let trends = LifePulse.trends(data,days:7,now:now,calendar:cal,targets:[.water:20])
        precondition(trends.count == 3)
        let water = trends.first{$0.kind == .water}!
        precondition(water.current == 20 && water.prior == 100 && water.reached == 1 && water.recordedDays == 2)
        let expense = trends.first{$0.kind == .expense}!
        precondition(expense.current == 185 && expense.prior == 40)
        precondition(trends.first{$0.kind == .work}!.current == nil)
        precondition(LifePulse.trends(data,days:Int.max,now:now,calendar:cal,targets:[:]).isEmpty)
        print("PASS • dependencies, duplicate IDs, cycles, propagation, goal progress, DST windows, unknown days, targets and cents")
    }
}
