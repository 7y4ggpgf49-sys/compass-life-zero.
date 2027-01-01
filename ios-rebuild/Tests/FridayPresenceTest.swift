import Foundation

@main enum FridayPresenceTest {
    static func main() {
        for bits in 0..<64 {
            func bit(_ i:Int) -> Bool { bits & (1 << i) != 0 }
            let selected = FridayPresenceController.select(active:bit(0),occupied:bit(1),message:bit(2),listening:bit(3),speaking:bit(4),thinking:bit(5))
            if !bit(0) || bit(1) { precondition(selected == .standby) }
            else if bit(3) { precondition(selected == .listening) }
            else if bit(2) { precondition(selected == .message) }
            else if bit(4) { precondition(selected == .speaking) }
            else { precondition(selected == (bit(5) ? .reasoning : .standby)) }
        }
        var layouts = 0
        for width in [0,90,280,320,390,490,540,640,852,1024] {
            for height in [0,112,160,320,390,640,812,1024] {
                let size = CGSize(width:width,height:height)
                for flags in 0..<8 {
                    let panel = flags & 1 != 0
                    let frame = FridayStageFraming(size:size,panel:panel,presentation:flags & 2 != 0,largeText:flags & 4 != 0)
                    precondition(frame.diameter >= 0 && frame.panelHeight >= 0 && frame.panelWidth >= 0)
                    precondition(frame.diameter <= min(size.width,size.height))
                    if frame.sideways {
                        precondition(frame.diameter + frame.gap + frame.panelWidth <= size.width + 0.001)
                        precondition(frame.panelHeight == size.height)
                    } else {
                        precondition(frame.diameter + frame.gap + frame.panelHeight <= size.height + 0.001)
                        precondition(frame.panelWidth <= size.width)
                    }
                    if !panel { precondition(frame.diameter == min(size.width,size.height) && frame.gap == 0) }
                    if panel && width > 0 && height > 0 { precondition(frame.panelWidth > 0 && frame.panelHeight > 0 && frame.diameter > 0) }
                    layouts += 1
                }
            }
        }
        print("PASS •",layouts,"cinematic safe-region layouts (geometry only)")
        var ribbons = FridayRibbonBudget()
        for reduced in [true,false] {
            for _ in 0..<90 {
                let prior = ribbons.detail
                ribbons.update(interval:1.0/60,reduced:reduced)
                precondition(abs(ribbons.detail-prior)<0.051)
                for index in 0..<6 {
                    precondition(FridayRibbonBudget.weight(index:index,detail:ribbons.detail)==1)
                }
            }
            precondition(ribbons.detail == (reduced ? 0 : 1))
        }
        for diameter in [48.0,88,110,250,520,1024] {
            let count = 144/FridayRibbonBudget.sampleStep(diameter:diameter)
            precondition(count >= (diameter>110 ? 144 : 48))
            precondition(FridayRibbonBudget.stroke(radius:diameter/2)<=1.25)
        }
        precondition((0..<27).filter { FridayRibbonBudget.weight(index:$0,detail:0)>0 }.count == 6)
        print("PASS • stable core paths, bounded stroke, gradual detail loss and recovery")
        for blink in [0.0,0.25,0.5,0.98,1.0] {
            for brow in [-1.0,0.0,0.5,1,.nan] {
                let weights = ProjectionPose.weights(blink:blink,jaw:1,smile:0.5,brow:brow,shimmer:0.3)
                precondition(weights[0] == blink && weights.allSatisfy { (0...1).contains($0) })
                let neutral = 1-weights.reduce(0,+)
                precondition(neutral >= -1e-9 && abs(neutral*5.33+weights.reduce(0){$0+$1*5.33}-5.33)<1e-9)
            }
        }
        print("PASS • normalized absolute morphs preserve the collar through blink and speech")
        for hz in [30,60,120] {
            var body = ProjectionPose()
            for _ in 0..<hz*2 { body.advance(1/Double(hz),speed:0,waiting:true,active:true) }
            precondition(body.seat == 0 && body.stride == 0)
            for _ in 0..<hz*3 { body.advance(1/Double(hz),speed:0,waiting:true,active:true) }
            precondition(body.seat > 0.99 && body.lean > 0.99)
            for _ in 0..<hz*2 { body.advance(1/Double(hz),speed:0.9,waiting:false,active:true) }
            precondition(body.seat < 0.01 && abs(body.stride) > 0.1)
            body.advance(100,speed:1,waiting:false,active:false)
            precondition(body.seat == 0 && body.stride == 0)
        }
        print("PASS • suspended seat, travel and rest at 30/60/120 Hz")
        for form in FridayForm.allCases {
            let locked = FridayForm.resolve(preferred:form.rawValue,automatic:false,compact:false,conserve:false,engaged:true,travel:true)
            precondition(locked == form)
            let reduced = FridayForm.resolve(preferred:form.rawValue,automatic:false,compact:false,conserve:true,engaged:true,travel:false)
            precondition(reduced == .minimal)
        }
        precondition(FridayForm.resolve(preferred:"unknown",automatic:true,compact:true,conserve:false,engaged:true,travel:false) == .portrait)
        let signal = FridaySignal(speaking:false,listening:true,amplitude:0.8,frequency:0.4)
        precondition(signal.mouth == 0 && signal.pulse > 0 && signal.shimmer == 0)
        let off = FridaySignal(speaking:false,listening:false,amplitude:0.9,frequency:0.9)
        precondition(off.mouth == 0 && off.pulse == 0 && off.shimmer == 0)
        let on = FridaySignal(speaking:true,listening:false,amplitude:0.75,frequency:1)
        precondition(on.mouth == 0.75 && on.shimmer == 0.75)
        var samples = [Double]()
        for fps in [30,60,120] {
            var face = FridayExpression()
            let speaking = FridayPose(time:0,travel:0,turn:0,expression:1,gesture:1,mood:.speaking)
            for _ in 0..<(fps/10) { face.update(pose:speaking,signal:on,elapsed:1/Double(fps),snap:false) }
            samples.append(face.jaw)
            precondition(face.jaw > 0.7)
            face.update(pose:speaking,signal:off,elapsed:1/Double(fps),snap:false)
            precondition(face.jaw == 0)
        }
        precondition(samples.allSatisfy { abs($0-samples[0]) < 0.000001 })
        let start = Date()
        var total = 0
        for mood in SingularityMood.allCases {
            precondition((FridayEnergy.forMood(mood) == .verified) == (mood == .celebrating))
            for i in 0..<60 {
                let pose = FridayPose(time:Double(i)*0.1,travel:1,turn:1,expression:1,gesture:1,mood:mood)
                precondition((0...1).contains(pose.blink))
                for p in FridaySpark.pool {
                    let point = pose.spark(p,scatter:Double(i)/60,turbulence:1)
                    precondition(point.x.isFinite && point.y.isFinite)
                    total += 1
                }
            }
        }
        print("PASS • forms, states, playback gating and",total,"particle positions in",Date().timeIntervalSince(start),"s (math only)")
    }
}
