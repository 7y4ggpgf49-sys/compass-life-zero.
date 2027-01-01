import Foundation

enum Project365Plan {
    enum Goal:String,CaseIterable,Codable {
        case general = "Balanced", strength = "Strength", boxing = "Boxing", endurance = "Endurance"
    }
    struct Move:Codable,Equatable,Identifiable {
        var id = UUID()
        var title:String
        var region:String
        var sets:Int
        var reps:Int
        var minutes:Int
        var load = 0.0
        var completed = 0
        var prescription:String {
            minutes > 0 ? "\(sets) × \(minutes) min" : "\(sets) × \(reps) reps at \(load.formatted()) lb"
        }
    }
    struct Day:Codable,Equatable,Identifiable {
        let index:Int
        let date:Date
        let phase:String
        let title:String
        var moves:[Move]
        var rest:Bool
        var minutes:Int
        var effort = 5
        var note = ""
        var timerStart:Date?
        var accrued = 0.0
        var breakEnd:Date?
        var id:Int { index }
        // Validate before constructing stepper ranges, doing arithmetic or binding a ForEach.
        var safeToResume:Bool {
            guard (0..<365).contains(index),date.timeIntervalSinceReferenceDate.isFinite,
                  (0...600).contains(minutes),(1...10).contains(effort),
                  accrued.isFinite,accrued >= 0,moves.count <= 25,
                  Set(moves.map(\.id)).count == moves.count else { return false }
            return moves.allSatisfy { move in
                (1...20).contains(move.sets) && (0...move.sets).contains(move.completed)
                && (0...90).contains(move.minutes) && (0...100).contains(move.reps)
                && (move.minutes > 0 || move.reps > 0) && (0...1500).contains(move.load)
            }
        }
        var completed:Int { moves.reduce(0) { $0 + $1.completed } }
        var target:Int { moves.reduce(0) { $0 + $1.sets } }
        var volume:Double { moves.reduce(0) { $0 + Double($1.completed * $1.reps) * $1.load } }
        func elapsed(_ now:Date) -> Int {
            let seconds = accrued + max(0,timerStart.map { now.timeIntervalSince($0) } ?? 0)
            return Int(min(86_400,max(0,seconds)))
        }
        mutating func toggleTimer(_ now:Date) {
            if timerStart == nil { timerStart = now }
            else { accrued = Double(elapsed(now)); timerStart = nil }
        }
        var report:String {
            var lines = ["Day \(index+1) • " + (rest ? "Recovery" : title),date.formatted(date:.abbreviated,time:.omitted)]
            if !rest {
                lines.append("\(minutes) min • effort \(effort)/10 • \(volume.formatted()) lb volume")
                for move in moves where move.completed > 0 {
                    lines.append("\(move.title) • \(move.completed) completed of \(move.prescription)")
                }
            }
            if !note.isEmpty { lines.append(note) }
            return lines.joined(separator:"\n")
        }
    }

    static func plan(_ index:Int,start:Date,goal:Goal,days:Int,easy:Bool,calendar:Calendar = .current) -> Day {
        let i = min(364,max(0,index))
        let week = i/7, weekday = i%7
        let active = days == 3 ? [0,2,4] : days == 4 ? [0,1,3,5] : [0,1,2,4,5]
        let deload = week%4 == 3 || i >= 357
        let phase = i == 364 ? "Year review" : deload ? "Recovery week" : ["Foundation","Capacity","Technique","Consolidation"][min(3,week/13)]
        let date = calendar.date(byAdding:.day,value:i,to:calendar.startOfDay(for:start)) ?? start
        let patterns:[String]
        switch goal {
        case .general: patterns = ["Lower body","Easy cardio","Upper body","Footwork","Core"]
        case .strength: patterns = ["Lower body","Upper body","Core","Lower body","Upper body"]
        case .boxing: patterns = ["Footwork","Core","Shadowboxing","Easy cardio","Upper body"]
        case .endurance: patterns = ["Easy cardio","Core","Intervals","Lower body","Easy cardio"]
        }
        guard let slot = active.firstIndex(of:weekday), i != 364 else {
            return Day(index:i,date:date,phase:phase,title:"Recovery",moves:[],rest:true,minutes:0)
        }
        let title = patterns[slot]
        let rounds = easy || deload ? 1 : (week < 13 ? 2 : 3)
        let reps = easy || deload ? 6 : 8 + 2*(week%4)
        func exercise(_ name:String,_ region:String) -> Move { Move(title:name,region:region,sets:rounds,reps:reps,minutes:0) }
        func timed(_ name:String,_ count:Int,_ minutes:Int) -> Move { Move(title:name,region:"Cardio",sets:count,reps:0,minutes:minutes) }
        var moves = [timed("Gentle warm-up and joint mobility",1,5)]
        switch title {
        case "Lower body": moves += [exercise("Chair squat","Legs"),exercise("Glute bridge","Legs"),exercise("Supported calf raise","Legs")]
        case "Upper body": moves += [exercise("Wall push-up","Chest"),exercise("Prone W raise","Back"),exercise("Wall slide","Shoulders")]
        case "Core": moves += [exercise("Bird dog","Core"),exercise("Dead bug","Core"),exercise("Standing knee raise","Core")]
        case "Footwork": moves += [timed("Stance and step-slide",rounds,2),timed("Pivot and reset",rounds,1)]
        case "Shadowboxing": moves += [timed("Easy jab and guard reset",rounds,1),timed("Light jab-cross, step back",rounds,2)]
        case "Intervals": moves += [timed("Walk briskly 1 min, easy 2 min",rounds+1,3)]
        default: moves += [timed("Conversation-pace walk or bike",1,rounds*5)]
        }
        moves.append(timed("Easy cooldown",1,4))
        return Day(index:i,date:date,phase:phase,title:title,moves:moves,rest:false,minutes:moves.reduce(0) { $0+$1.sets * ($1.minutes > 0 ? $1.minutes : 2) })
    }

    static func streak(days:Set<Int>,through today:Int) -> (current:Int,best:Int) {
        guard today >= 0 else { return (0,0) }
        var run = 0, best = 0
        for i in 0...min(364,today) {
            if days.contains(i) { run += 1; best = max(run,best) }
            else if i != today { run = 0 }
        }
        return (run,best)
    }
}
