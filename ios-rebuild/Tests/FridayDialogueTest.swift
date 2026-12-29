import Foundation

@main enum FridayDialogueTest {
    static func main() {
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
        var previous:String?
        for _ in 0..<100 {
            let next = FridayDialogue.starter(period:"evening",weekday:"Monday",playful:true,previous:previous)
            precondition(next != previous)
            previous = next
        }
        print("Friday interruption, playback echo, preference, recall and opener checks passed")
    }
}
