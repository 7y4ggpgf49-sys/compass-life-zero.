import Foundation

/// Command-line soak for portable logic only. No audio devices, network,
/// private records, renderer or app container. Checkpoints are cumulative.
@main enum ProjectionEndurance {
    static func main() throws {
        let marks = [30,120,300,900,1800]
        let stop = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 30
        precondition(marks.contains(stop))
        let data = try ["Mobile","Studio"].map { try Data(contentsOf:URL(fileURLWithPath:"Sources/Friday"+$0+".bin")) }
        var body = ProjectionPose(),face = FridayExpression(),budget = MotionBudget()
        let bounds = CGRect(x:40,y:160,width:350,height:294)
        let left = CGPoint(x:46,y:176),right = CGPoint(x:375,y:426)
        let wall = CGRect(x:135,y:240,width:145,height:115)
        var travel = FridayFlight(left)
        var transfers = 0
        let moods = SingularityMood.allCases
        let start = ProcessInfo.processInfo.systemUptime
        var tick = 0,reads = 0,index = 0,slowest = 0.0,prior = start
        print("Portable wall-clock soak • synthetic signals, no rendering or microphone")
        while true {
            let now = ProcessInfo.processInfo.systemUptime
            let elapsed = now-start,delta = now-prior
            prior = now
            slowest = max(slowest,delta)
            if elapsed >= Double(reads)*15 {
                let model = try ProjectionAsset.decode(data[reads%2])
                precondition(model.model.names.count == 74)
                reads += 1
            }
            let speed = max(0,sin(elapsed*0.48))
            let mood = moods[(tick/45)%moods.count]
            let pose = FridayPose(time:elapsed,travel:speed,turn:sin(elapsed),expression:1,gesture:1,mood:mood)
            let signal = FridaySignal(speaking:mood == .speaking,listening:mood == .listening,amplitude:abs(cos(elapsed)),frequency:0.51)
            face.update(pose:pose,signal:signal,elapsed:delta,snap:false)
            body.advance(delta,speed:speed,waiting:speed == 0,active:tick%1200 != 1199)
            budget.sample(delta,rate:60)
            let space = CGRect(x:0,y:55,width:430,height:tick%180 < 90 ? 734 : 463)
            if tick%480 == 0 {
                precondition(!travel.moving)
                travel.request(transfers%2 == 0 ? right : left,reason:.guidance,bounds:bounds,diameter:54,avoiding:[wall])
                precondition(travel.moving)
                transfers += 1
            }
            let old = travel.position
            travel.step(delta,rate:1)
            let point = travel.position
            precondition(point == old || travel.compression == 1)
            precondition(!wall.insetBy(dx:-31,dy:-31).contains(point))
            let panel = SingularityPolicy.bubble(center:point,size:CGSize(width:222,height:115),screen:space,diameter:54)
            precondition(space.contains(panel) && (0...1).contains(face.jaw) && (0...1).contains(body.seat))
            precondition((mood == .speaking || face.jaw == 0) && body.stride.isFinite && budget.interval.isFinite)
            tick += 1
            if elapsed >= Double(marks[index]) {
                print("PASS",marks[index],"s •",tick,"iterations,",transfers,"routes,",reads,"decodes, max loop gap",slowest,"seconds")
                fflush(stdout)
                if marks[index] == stop { break }
                index += 1
            }
            Thread.sleep(forTimeInterval:1.0/60)
        }
    }
}
