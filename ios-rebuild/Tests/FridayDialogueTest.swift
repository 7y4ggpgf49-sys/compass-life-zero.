import Observation
import Foundation

@main enum FridayDialogueTest {
    static func main() async {
        let panel = FridayPanelState()
        final class Counter: @unchecked Sendable {
            let lock = NSLock()
            private var changes = 0
            func increment() { lock.withLock { changes += 1 } }
            var value:Int { lock.withLock { changes } }
        }
        let navigation = FridayNavigationState()
        let openChanges = Counter(),locationChanges = Counter()
        _ = withObservationTracking { navigation.area } onChange: { locationChanges.increment() }
        _ = withObservationTracking { navigation.openRequest } onChange: { openChanges.increment() }
        let activity = FridayActivityState("idle")
        let accents = Counter()
        _ = withObservationTracking { activity.current } onChange: { accents.increment() }
        precondition(!activity.transition(to:"idle") && accents.value == 0)
        precondition(activity.transition(to:"navigating") && accents.value == 1)
        precondition(activity.transition(to:"idle") && activity.current == "idle")
        precondition(locationChanges.value == 0 && openChanges.value == 0)
        print("PASS • navigation accents notify only their readers and skip repeat values")
        navigation.origin = "Life"
        navigation.menu = true
        navigation.expanded = true
        precondition(openChanges.value == 0 && locationChanges.value == 0)
        navigation.openRequest = UUID()
        precondition(openChanges.value == 1 && locationChanges.value == 0)
        navigation.area = "Assistant"
        precondition(locationChanges.value == 1)
        print("PASS • location and navigation subscriptions invalidate independently")
        let textChanges = Counter(),pinChanges = Counter()
        _ = withObservationTracking { panel.text } onChange: { textChanges.increment() }
        _ = withObservationTracking { panel.bubblePinned } onChange: { pinChanges.increment() }
        panel.absorbing = true
        panel.touchingBubble = true
        panel.burst = UUID()
        precondition(pinChanges.value == 0 && textChanges.value == 0)
        panel.bubblePinned = true
        precondition(pinChanges.value == 1 && textChanges.value == 0)
        panel.text = "Next message"
        precondition(textChanges.value == 1)
        print("PASS • bubble observation isolates text, pin, gesture and transition invalidations")
        precondition(FridayDialogue.interruption("Hey Friday, wait!",output:"We have a meeting."))
        precondition(!FridayDialogue.interruption("Friday, stop",output:"You can say Friday stop."))
        precondition(!FridayDialogue.interruption("stop",output:"Nothing scheduled."))
        precondition(!FridayDialogue.interruption("Friday stop listening",output:"Good morning."))
        precondition(FridayDialogue.preference("Less sarcasm!")?.1 == 0)
        precondition(FridayDialogue.preference("they told me more jokes") == nil)
        precondition(FridayDialogue.followUp("yes",after:"What about the schedule?",topic:"conflict",pending:false) == .planner)
        precondition(FridayDialogue.followUp("yes",after:"Confirm?",topic:"gap",pending:true) == nil)
        precondition(FridayDialogue.followUp("No thanks",after:"Want to talk?",topic:"hello",pending:false) == .decline)
        precondition(FridayDialogue.followUp("sure",after:"A task is due.",topic:"task",pending:false) == nil)
        precondition(FridayDialogue.localFollowUp("I'm tired",turn:0).contains("one thing"))
        let rows = ["user · I prefer hiking\n\nassistant · Drive to the river","user · River hiking in June","user · River hiking in June"]
        let matches = FridayDialogue.relevant("river hiking",rows:rows)
        precondition(matches.count == 3 && matches[0].contains("June"))
        precondition(FridayDialogue.relevant("a",rows:rows).isEmpty)
        let choices = ["cedar field trip north", "field cedar", "Meet in Cedar Field on Tuesday"]
        precondition(FridayDialogue.relevant("cedar FIELD",rows:choices,limit:1) == [choices[0]])
        precondition(FridayDialogue.relevant("cedar FIELD",rows:Array(choices.dropFirst()),limit:1) == [choices[2]])
        precondition(FridayDialogue.relevant("Li",rows:["Light","Li is the contact"]) == ["Li is the contact"])
        precondition(FridayDialogue.relevant("is",rows:["Li is the contact"]).isEmpty)
        precondition(FridayDialogue.relevant("42",rows:["142","Route 42"]) == ["Route 42"])
        print("PASS • exact phrase ranking and short whole-token recall")
        let deep = "user · compass cedar" + String(repeating:" 🌿 ",count:5000) + "coral borneo"
        precondition(FridayDialogue.relevant("cedar",rows:[deep]).first?.contains("cedar") == true)
        precondition(FridayDialogue.relevant("borneo",rows:[deep]).first?.contains("borneo") == true)
        let crossing = String(repeating:" ",count:397)+"sunflower field"
        precondition(FridayDialogue.relevant("sunflower",rows:[crossing]).first?.contains("sunflower") == true)
        precondition(FridayDialogue.relevant("copper",rows:["copper","copper","copper mine"],limit:1)==["copper"])
        precondition(FridayDialogue.relevant("copper",rows:["copper"],limit:0).isEmpty)
        print("PASS • recall spans long archives, interior Unicode and cross-window matches")
        let large = (0..<120).map { i in "\(i) archaeology. " + String(repeating:"water journal ",count:800) }
        let start = Date()
        let hits = await Task.detached { FridayDialogue.relevant("archaeology",rows:large,limit:12) }.value
        precondition(hits.count == 12 && hits.first?.hasPrefix("0 archaeology") == true)
        print("PASS • bounded results from 120 synthetic chats, 1.34M characters in",Date().timeIntervalSince(start),"s")
        let interrupted = await Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return FridayDialogue.relevant("archaeology",rows:large,limit:12)
        }.value
        precondition(interrupted.isEmpty)
        print("PASS • interrupted recall")
        var previous:String?
        for _ in 0..<100 {
            let next = FridayDialogue.starter(period:"evening",weekday:"Monday",playful:true,previous:previous)
            precondition(next != previous)
            previous = next
        }
        print("Friday interruption, playback echo, preference, recall and opener checks passed")
    }
}
