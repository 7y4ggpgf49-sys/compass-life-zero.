import Foundation
@main enum Bench {
 static func main() throws {
    let time = Date()
    var book = CrewBook()
    let start = Date()
    for n in 0..<1000 {
        let job = CrewJob(objective:"Fixture "+String(n),team:["executive","secretary"],tools:[.commitments,.reminders],due:time)
        try book.enqueue(job,now:time)
        try book.approve(0,now:time)
        for _ in 0..<2 {
            book.jobs[0].state = .running
            let result = String(repeating:"x",count:1000)
            try book.completeStep(0,first:result,second:result,elapsed:0.1,now:time)
        }
        if [9,99,499,999].contains(n) {
            let stamp = Date()
            let data = try JSONEncoder().encode(book)
            var copy = try JSONDecoder().decode(CrewBook.self,from:data)
            precondition(copy == book)
            try copy.recover(now:time)
            precondition(copy == book && copy.next(now:time)==nil)
            print("Local history • missions, JSON bytes, round-trip seconds",n+1,data.count,Date().timeIntervalSince(stamp))
        }
    }
    print("PASS • 1,000 synthetic two-step missions, no replay. Wall time",Date().timeIntervalSince(start))
 }
}
