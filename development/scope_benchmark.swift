import Foundation
@main enum Bench {
 static func main() throws {
  for size in [256,512,1024,2048] {
   var rows:[VerificationItem] = []
   for i in (0..<size).reversed() {
    let dependencies:[String] = i == 0 ? [] : ["q"+String(i-1)]
    rows.append(.init(id:"q"+String(i),title:"t",kind:"Button",source:"test",revision:"1",route:nil,dependencies:dependencies))
   }
   var ledger = VerificationLedger()
   try ledger.install(rows,build:"A")
   rows[size-1] = .init(id:"q0",title:"t",kind:"Button",source:"test",revision:"2",route:nil,dependencies:[])
   var values:[Double] = []
   for _ in 0..<3 {
    var copy = ledger
    let start = ProcessInfo.processInfo.systemUptime
    try copy.install(rows,build:"B")
    values.append((ProcessInfo.processInfo.systemUptime-start)*1000)
    precondition(copy.changes.last?.modified.count == size)
   }
   print(size,values.sorted()[1])
  }
 }
}
