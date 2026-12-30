import Foundation

@main enum FridayPersonalityTest {
    static func main() {
        typealias Policy = FridayPersonalityPolicy
        for mask in 0..<64 {
            func flag(_ n:Int) -> Bool { mask & (1 << n) != 0 }
            let input = Policy.automaticInput(enabled:flag(0),authorized:flag(1),active:flag(2),silent:flag(3),speaking:flag(4),working:flag(5))
            precondition(input == (mask == 7))
        }
        precondition(Policy.preference(-3,accepted:false) == -3)
        precondition(Policy.preference(2,accepted:true) == 3)
        precondition(Policy.adjusted(20,affinity:-3,frequency:0) < 0)
        precondition(Policy.adjusted(90,affinity:-3,frequency:-1) == 90)
        print("64 automatic microphone states and initiative ranking passed")
        precondition(Policy.quiet(minute:22*60,start:22*60,end:7*60))
        precondition(Policy.quiet(minute:60,start:22*60,end:7*60))
        precondition(!Policy.quiet(minute:7*60,start:22*60,end:7*60))
        precondition(Policy.quiet(minute:100,start:0,end:0))
        precondition(Policy.quiet(minute:150,start:100,end:200))
        precondition(!Policy.quiet(minute:200,start:100,end:200))
        let cal = Calendar(identifier:.gregorian)
        let now = cal.date(from:DateComponents(year:2026,month:10,day:4,hour:12))!
        let history = [Policy.Receipt(token:"seen",date:now.addingTimeInterval(-1800))]
        func allowed(_ enabled:Bool=true,_ quiet:Bool=false,_ interval:Int=30,_ limit:Int=2) -> Bool {
            Policy.allowed(now:now,enabled:enabled,silenced:quiet,interval:interval,limit:limit,records:history,calendar:cal)
        }
        precondition(allowed() && !allowed(false) && !allowed(true,true) && !allowed(true,false,60))
        precondition(!allowed(true,false,30,1) && !allowed(true,false,-1))
        let seen = Policy.Candidate(token:"seen",score:99,text:"prior")
        let fresh = Policy.Candidate(token:"fresh",score:25,text:"new")
        precondition(Policy.choose([fresh,seen],history:history,now:now)?.token == "fresh")
        precondition(Policy.choose([seen],history:history,now:now) == nil)
        precondition(Policy.title("Secret",allowed:false) == nil)
        precondition(Policy.title("https://example.com",allowed:true) == nil)
        precondition(Policy.title("A\n B",allowed:true) == "A B")
        let suite = UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        defer { prefs.removePersistentDomain(forName:suite) }
        precondition(FridayStyle.forBackend(origin:"https://test",prefs:prefs) == nil)
        prefs.set("https://test",forKey:"friday.style.destination")
        prefs.set("untrusted instructions",forKey:"friday.style.tone")
        precondition(FridayStyle.forBackend(origin:"https://new",prefs:prefs) == nil)
        prefs.set(0,forKey:"friday.style.sarcasm")
        precondition(FridayStyle.current(prefs).instruction.contains("Avoid sarcasm"))
        precondition((FridayStyle.forBackend(origin:"https://test",prefs:prefs)?["levels"] as? [Int]) == [0,1,1])
        prefs.removeObject(forKey:"friday.style.sarcasm")
        let style = FridayStyle.forBackend(origin:"https://test",prefs:prefs)!
        precondition(style.count == 4 && (style["tone"] as? String) == "natural")
        precondition(!FridayStyle.current(prefs).instruction.contains("untrusted instructions"))
    }
}
