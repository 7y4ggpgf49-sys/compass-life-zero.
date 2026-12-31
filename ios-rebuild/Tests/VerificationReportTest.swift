import Foundation

@main enum VerificationReportTest {
    static func main() throws {
        func item(_ id:String,_ kind:String) -> VerificationItem {
            .init(id:id,title:"Sample",kind:kind,source:"Sources/Test.swift:1",revision:"a",route:nil,dependencies:[])
        }
        let items = [item("a","Appearance"),item("b","Storage"),item("c","Voice"),item("d","Input")]
        var book = VerificationLedger()
        try book.install(items,build:"1.6 (55)")
        book.record("a",.blocked,method:"User",evidence:"iPhone • 26.0 • thermal 1",comment:"private-value")
        book.record("b",.fail,method:"private-value",evidence:"private-value")
        book.record("c",.pass,method:"Local diagnostic")
        book.search = "private-value"
        book.guidance = GuideSession(deferred:["b"],comment:"private-value",attempts:["b":2])
        let report = try VerificationReport(items:items,book:book,setup:["a":.ready],directive:false)
        let text = try report.text()
        precondition(text.contains("coverage") && text.contains("2 / 4") && text.contains("1 / 2"))
        precondition(text.contains("Guided reopen requests • 2") && text.contains("Deferred in current session"))
        precondition(text.contains("thermal 1") && !text.contains("private-value"))
        let data = try report.json()
        precondition(!String(decoding:data,as:UTF8.self).contains("private-value"))
        let result = try JSONSerialization.jsonObject(with:data) as? [String:Any]
        precondition((result?["entries"] as? [Any])?.count == 4)
        let directive = try VerificationReport(items:items,book:book,setup:[:],directive:true)
        precondition(directive.entries.map { $0.feature.id } == ["b","a"])
        let server = VerificationReport.Probe(id:"connection.server",at:Date(),build:"55",automatic:true,confirmed:false,failed:true,code:429)
        let service = item("connection.server.Relaunch","Integration scenario")
        let selected = try VerificationReport(items:[service],book:book,setup:[:],directive:false,probes:[server])
        let checked = try selected.text()
        precondition(checked.contains("rate limit") && checked.contains("Not tested"))
        let omitted = try VerificationReport(items:items,book:book,setup:[:],directive:false,probes:[server])
        precondition(omitted.checks.isEmpty)
        let empty = try VerificationReport(items:[],book:book,setup:[:],directive:true)
        precondition(empty.entries.isEmpty)
        print("PASS • report selection, counts, privacy, user evidence, failure priorities and JSON")
    }
}
