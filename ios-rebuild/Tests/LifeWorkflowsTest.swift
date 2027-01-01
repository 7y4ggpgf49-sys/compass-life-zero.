import Foundation

@main enum LifeWorkflowsTest {
    static func main() {
        let schemas = LifeArea.allCases.flatMap(\.kinds)
        precondition(Set(schemas).count == schemas.count)
        for kind in schemas {
            let input = LifeEntry(kind)
            let review = LifeProjectDraft(original:input)
            let proposal = review.extract("Title: Sample\ncommand: send an email\nstate: Done\nlink: https://example.com")
            precondition(proposal.values == ["Title":"Sample"])
            precondition(review.extract("Title: One\nTitle: Two").conflicts == ["Title"])
            let result = try! review.applying(proposal.values,to:input)
            precondition(result.title == "Sample" && result.state == input.state && result.link == input.link)
            precondition((try? review.applying(proposal.values,to:result)) == nil)
            precondition((try? review.applying(["Title":"Sample","command":"Send"],to:input)) == nil)
        }
        let draft = LifeProjectDraft(original:LifeEntry(.rent))
        let values = draft.extract("Title: Flat\nMonthly rent: 1200\nDeposit: 900")
        precondition((try? draft.applying(values.values,to:draft.original))?.n("Monthly rent") == 1200)
        precondition((try? draft.applying(["Title":"Flat","Deposit":"NaN"],to:draft.original)) == nil)
        print("PASS • \(schemas.count) Life project forms, draft isolation, conflicts and field validation")
        var person = LifeEntry(.person,group:"Maya")
        person.title = "Maya"
        person["Interests"] = "reading, hiking"
        person["Gift limit"] = "40"
        let gifts = LifeWorkflows.gifts(person,occasion:"Graduation")
        precondition(gifts.contains("poem") && gifts.contains("scenic route"))
        var note = LifeEntry(.conversation,group:"Maya")
        note["What happened"] = "the missing tickets"
        let message = LifeWorkflows.communication(person,related:[note],tone:"Warm")
        precondition(message.contains("missing tickets"))
        note.group = "Other"
        let separate = LifeWorkflows.communication(person,related:[note],tone:"Direct")
        precondition(!separate.contains("missing tickets"))
        var application = LifeEntry(.job)
        application["My skills"] = "Excel"
        let job = LifeWorkflows.job(application,posting:"Excel required. SQL preferred.")
        precondition(job.contains("1 of 2") && job.contains("sql"))
        var article = LifeEntry(.article)
        article["Claim"] = "A claim"
        article["Supporting passage"] = "Excerpt"
        article.link = "https://example.org"
        article.state = "Supported"
        precondition(LifeWorkflows.assessment("A claim",evidence:[article]).contains("Single-domain"))
        var other = article
        other.link = "https://example.net"
        precondition(LifeWorkflows.assessment("A claim",evidence:[article,other]).contains("Corroboration"))
        other.state = "Contradicted"
        precondition(LifeWorkflows.assessment("A claim",evidence:[article,other]).contains("Contested"))
        precondition(LifeWorkflows.assessment("Sales might grow",evidence:[]).contains("assumption"))
        precondition(LifeWorkflows.dollars("From $1,249.99 per month") == 1249.99)
        precondition(LifeWorkflows.dollars("Ask seller") == nil)
        let extraction = LifeWorkflows.extraction(#"<h1>Overview</h1><script><h1>Hide</h1></script><a href="https://example.com/link">Read</a>"#,readable:"Check $30 on 2026-08-04")
        precondition(extraction.contains("Overview") && !extraction.contains("Hide") && extraction.contains("https://example.com/link"))
        let safety = LifeWorkflows.vehicle("Flashing light P0301")
        precondition(safety.contains("misfire") && safety.contains("Pull over"))
        print("Life workflow checks passed")
    }
}
