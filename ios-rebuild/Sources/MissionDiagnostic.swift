import Foundation
import SwiftData

/// Uses an ephemeral container and a unique, disposable encrypted archive.
/// Never opens the shared mission book, consults a model or schedules a job.
@MainActor enum MissionDiagnostic {
    static func check() throws {
        let url = DeviceEnvelope.file("AgentDiagnostic-"+UUID().uuidString)
        defer { try? DeviceEnvelope.remove(url) }
        let schema = Schema([DailyRecord.self,CompassTask.self,TaskPlan.self])
        let store = try ModelContainer(for:schema,configurations:[ModelConfiguration(schema:schema,isStoredInMemoryOnly:true)])
        let db = ModelContext(store)
        let now = Date()
        let title = "Fixture "+UUID().uuidString
        db.insert(CompassTask(title:title,dueDate:now))
        guard let yesterday = Calendar.current.date(byAdding:.day,value:-1,to:now) else { throw CrewFault.invalid }
        let income = DailyRecord("Income","fixture",8400)
        let expense = DailyRecord("Expense","fixture",2100)
        income.created = yesterday
        expense.created = yesterday
        db.insert(income)
        db.insert(expense)
        try db.save()
        var book = CrewBook()
        let job = CrewJob(objective:"Isolated checks",team:["executive","finance"],tools:[.taskPriorities,.monthlyCashFlow],due:now)
        try book.enqueue(job,now:now)
        guard (try? book.authorize(book.jobs[0],now:now)) == nil else { throw CrewFault.forbidden }
        try book.approve(0,now:now)
        for expected in [title,LifePulse.Measure.income.format(6300)] {
            let (_,tool) = try book.authorize(book.jobs[0],now:now)
            book.jobs[0].mark(.running,"Fixture",at:now)
            let a = try CrewSources.read(tool,container:store)
            let b = try CrewSources.read(tool,container:store)
            guard a.contains(expected) else { throw CrewFault.mismatch }
            try book.completeStep(0,first:a,second:b,elapsed:0,now:now)
            let commit = try DeviceEnvelope.prepare(book,to:url)
            try commit()
            guard let reload = try DeviceEnvelope.load(CrewBook.self,from:url),reload == book else { throw CrewFault.mismatch }
            book = reload
            try book.recover(now:now)
        }
        guard book.jobs.count == 1,book.jobs[0].findings.count == 2,book.jobs[0].state == .completed,
              book.next(now:now) == nil else { throw CrewFault.mismatch }
        try DeviceEnvelope.remove(url)
        guard try DeviceEnvelope.load(CrewBook.self,from:url) == nil else { throw CrewFault.mismatch }
    }
}
