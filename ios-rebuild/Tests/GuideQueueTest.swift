import Foundation

@main enum GuideQueueTest {
    static func main() throws {
        func item(_ id:String,_ kind:String,_ deps:[String] = []) -> VerificationItem {
            .init(id:id,title:id,kind:kind,source:"isolated",revision:"1",route:1,dependencies:deps)
        }
        let rows = [item("workspace.one","Workspace",["workspace.two"]),item("workspace.two","Workspace",["workspace.one"]),item("life.name","Interview"),item("life.job","Interview"),item("auto.Storage","Diagnostic"),item("button","Button"),item("connection.mail.probe","Connection check"),item("connection.mail","Connection")]
        let tagged = VerificationItem(id:"exact",title:"USD",kind:"Input",source:"Sources/Budget.swift:23",revision:"2",route:1,dependencies:[],scene:"Budget",fieldLine:23)
        precondition(tagged.matchesField(file:"Compass/Budget.swift",line:23))
        precondition(!tagged.matchesField(file:"Compass/Budget.swift",line:24))
        precondition(!tagged.matchesField(file:"Compass/Account.swift",line:23))
        var book = VerificationLedger()
        try book.install(rows,build:"66")
        var s = GuideSession()
        s.migrate("66")
        let map:[String:SetupState] = ["life.job":.exempt]
        precondition(s.queue([tagged],ledger:book,setup:[:]) == ["exact"])
        let initial = s.queue(rows,ledger:book,setup:map)
        precondition(initial.first == "auto.Storage" && initial.count == 6 && Set(initial).count == initial.count)
        precondition(initial.firstIndex(of:"connection.mail")! < initial.firstIndex(of:"connection.mail.probe")!)
        precondition(s.queue(rows,ledger:book,setup:map,draft:"life.name").first == "life.name")
        s.current = "life.name";s.advance(deferItem:true)
        precondition(!s.queue(rows,ledger:book,setup:map).contains("life.name") && book.verdict("life.name") == .untested)
        s.previous();s.paused = true;s.comment = "isolated"
        book.guidance = s
        let recovered = try JSONDecoder().decode(VerificationLedger.self,from:JSONEncoder().encode(book))
        precondition(recovered.guidance?.current == "life.name" && recovered.guidance?.comment == "isolated" && recovered.guidance?.paused == true)
        precondition(recovered.guidance?.presentsGuide(requested:true,resolvedID:"life.name") == false)
        var resumed = s
        resumed.paused = false
        let restored = try JSONDecoder().decode(GuideSession.self,from:JSONEncoder().encode(resumed))
        precondition(!restored.presentsGuide(requested:false,resolvedID:"life.name"))
        precondition(!restored.presentsGuide(requested:true,resolvedID:nil))
        precondition(restored.presentsGuide(requested:true,resolvedID:"life.name"))
        resumed.advance(deferItem:false)
        precondition(!resumed.presentsGuide(requested:true,resolvedID:nil))
        s.mode = .interview
        precondition(s.queue(rows,ledger:book,setup:["life.job":.ready,"life.name":.exempt]).isEmpty)
        book.record("button",.fail,method:"fixture")
        s.reviewed.insert("button")
        book.setup["connection.mail"] = .exempt
        let service = GuideSession(mode:.services)
        precondition(service.queue(rows,ledger:book,setup:map).isEmpty)
        s.mode = .failures
        precondition(s.queue(rows,ledger:book,setup:map) == ["button"])
        s.mode = .automatic
        book.record("auto.Storage",.pass,method:"fixture")
        precondition(s.queue(rows,ledger:book,setup:map).isEmpty)
        try book.install(rows,build:"67")
        s.migrate("67")
        precondition(s.queue(rows,ledger:book,setup:map) == ["auto.Storage"])
        precondition(GuideIntent.parse("Continue where we stopped!") == .resume)
        precondition(GuideIntent.parse("Fix everything broken.") == .begin(.failures))
        precondition(GuideIntent.parse("do not skip this question") == nil)
        print("PASS • guided queue, cycles, deferral, relaunch, changes and exact commands")
    }
}
