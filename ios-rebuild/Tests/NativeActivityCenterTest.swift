import Foundation

@main enum NativeActivityCenterTest {
    static func main() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func job(_ state: CrewJob.State, offset: Double = 0) -> CrewJob {
            let date = now.addingTimeInterval(offset)
            var job = CrewJob(objective: "Activity fixture", team: ["fixture"], tools: [.milestones], due: date)
            job.mark(state, "Fixture", at: date)
            return job
        }
        let later = job(.queued, offset: 20), earlier = job(.queued), reading = job(.queued)
        let active = job(.running), approval = job(.approval), paused = job(.paused)
        let failed = job(.failed), blocked = job(.blocked)
        let finished = job(.completed), cancelled = job(.cancelled, offset: 1)
        let jobs = [later, earlier, reading, active, approval, paused, failed, blocked, finished, cancelled]
        let queue = NativeActivityQueue(jobs, reading: reading.id)
        precondition(queue.pending == [earlier, later])
        precondition(queue.running == [reading, active])
        precondition(queue.interrupted == [paused, failed, blocked])
        precondition(queue.approvals == [approval])
        precondition(queue.history == [cancelled, finished])
        precondition(NativeActivityQueue(jobs, reading: finished.id).running == [active])
        precondition(NativeActivityQueue([], reading: nil).running.isEmpty)

        func reject(_ snapshot: CrewJob, _ updated: CrewJob, cancel: Bool) {
            var current = updated
            do {
                try NativeActivityQueue.update(&current, expected: snapshot, cancel: cancel, now: now)
                fatalError("Stale or invalid transition accepted")
            } catch {
                precondition(current == updated)
            }
        }
        var changed = reading
        changed.objective = "Changed after confirmation opened"
        reject(reading, changed, cancel: true)
        reject(reading, changed, cancel: false)
        reject(finished, finished, cancel: true)
        reject(cancelled, cancelled, cancel: false)
        reject(approval, approval, cancel: false)
        reject(paused, paused, cancel: false)

        var book = CrewBook()
        let role = book.roles[0]
        try book.enqueue(CrewJob(objective: "Read local fixture", team: [role.id], tools: [role.tools[0]], due: now), now: now)
        try book.approve(0, now: now)
        let original = book.jobs[0]
        try NativeActivityQueue.update(&book.jobs[0], expected: original, cancel: false, now: now)
        precondition(book.jobs[0].state == .paused && !book.ready(book.jobs[0], now: now))
        let suspended = book.jobs[0]
        try NativeActivityQueue.update(&book.jobs[0], expected: suspended, cancel: true, now: now)
        precondition(book.jobs[0].state == .cancelled && book.jobs[0].ended == now)
        precondition(book.jobs[0].log.suffix(2).map(\.source) == ["paused", "cancelled"])
        let copy = try JSONDecoder().decode(CrewBook.self, from: JSONEncoder().encode(book))
        precondition(NativeActivityQueue(copy.jobs, reading: nil).history == book.jobs)
        print("Activity queue projection, stale action protection, approved pause, cancellation and mission history round trip passed")
    }
}
