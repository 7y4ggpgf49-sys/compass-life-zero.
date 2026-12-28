import Foundation

enum VitalAnalysis {
    struct Purchase {
        let merchant:String
        let cents:Int
        let day:Date
    }
    struct Flag:Identifiable {
        let id:String
        let total, prior, count, example:Int
        let reasons:[String]
    }
    static func merchant(_ value:String) -> String {
        value.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator:" ")
    }
    static func flags(_ rows:[Purchase], since:Date, minimum:Int) -> [Flag] {
        let grouped = Dictionary(grouping:rows.filter { $0.cents > 0 }) { merchant($0.merchant) }
        var results = [Flag]()
        for (name,items) in grouped where !name.isEmpty {
            let current = items.filter { $0.day >= since }
            let prior = items.filter { $0.day < since }.reduce(0) { $0 + $1.cents }
            let total = current.reduce(0) { $0 + $1.cents }
            guard total >= minimum, !current.isEmpty else { continue }
            var reasons = [String]()
            let repeats = Dictionary(grouping:current) { String($0.day.timeIntervalSince1970) + "/" + String($0.cents) }
            if repeats.values.contains(where:{ $0.count > 1 }) { reasons.append("Matching charge on the same day") }
            if current.count >= 4 { reasons.append("Frequent purchases") }
            if prior > 0 && total >= prior + max(minimum,prior/2) { reasons.append("Spending rose at least 50%") }
            if prior == 0 && total >= minimum*3 { reasons.append("New large expense against the prior period") }
            guard !reasons.isEmpty else { continue }
            results.append(Flag(id:name,total:total,prior:prior,count:current.count,example:total/current.count,reasons:reasons))
        }
        return results.sorted { $0.total == $1.total ? $0.id < $1.id : $0.total > $1.total }
    }

    static func target(current:Int, desired:Int, prior:Int, possible:Int) -> Int {
        let cap = max(1,min(desired,possible))
        guard current < cap else { return cap }
        return max(1,min(cap,current + (current >= prior ? 1 : 0)))
    }

    // Compare only days on which both measures were recorded.
    static func compare(_ ratings:[Date:Double], _ values:[Date:Double], split:Double) -> String? {
        let pairs = ratings.compactMap { day,rating in values[day].map { ($0,rating) } }
        let low = pairs.filter { $0.0 < split }.map { $0.1 }
        let high = pairs.filter { $0.0 >= split }.map { $0.1 }
        guard low.count >= 3 && high.count >= 3 else { return nil }
        let delta = high.reduce(0,+)/Double(high.count) - low.reduce(0,+)/Double(low.count)
        return String(format:"Mood difference %+.1f points · %d days at or above, %d below",delta,high.count,low.count)
    }

    static func bestTime(_ date:Date, now:Date, occupied:[Date], completed:[Date],
                         duration:Int, calendar:Calendar = .current) -> Date {
        guard date.timeIntervalSince(now) >= 3600, (0...720).contains(duration) else { return date }
        let hours = Dictionary(grouping:completed) { calendar.component(.hour,from:$0) }
        let day = occupied.filter { calendar.isDate($0,inSameDayAs:date) }
        func score(_ candidate:Date) -> Int {
            let conflicts = day.filter { item in
                let gap = item.timeIntervalSince(candidate)
                return gap >= -1800 && gap <= Double(duration + 20)*60
            }.count
            return min(8,hours[calendar.component(.hour,from:candidate)]?.count ?? 0) - conflicts*20
        }
        var result = date
        for delta in [-30,30,-60,60,-90,90,-120,120] {
            guard let value = calendar.date(byAdding:.minute,value:delta,to:date),
                  value.timeIntervalSince(now) >= 3600, calendar.isDate(value,inSameDayAs:date),
                  (7..<21).contains(calendar.component(.hour,from:value)),
                  let finish = calendar.date(byAdding:.minute,value:duration,to:value),
                  calendar.isDate(finish,inSameDayAs:date),calendar.component(.hour,from:finish) < 22 else { continue }
            if score(value) > score(result) { result = value }
        }
        return result
    }

    static func pantry(_ ingredients:[String], stock:[String:Int], servings:Int) -> [String] {
        var remaining = stock
        return ingredients.map { item in
            let name = merchant(item)
            if remaining[name,default:0] >= servings {
                remaining[name,default:0] -= servings
                return "✓ " + item
            }
            return item
        }
    }
}
