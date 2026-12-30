import Foundation

@main enum ConnectionAdapterTest {
    static func main() throws {
        let adapters = ConnectionAdapter.allCases
        precondition(Set(adapters.map(\.id)).count == adapters.count)
        for item in adapters {
            precondition(![item.title,item.test,item.coverage,item.requirement,item.capabilities].contains(""))
        }
        for probe in AccessProbe.allCases {
            precondition(adapters.filter { $0.probe == probe }.count == 1)
        }
        let initial = Date(timeIntervalSince1970:1700000000)
        var ledger = ConnectionLedger()
        func due(_ time:Date) -> Bool {
            ledger.due(now:time,active:true,available:true,conserving:false)
        }
        precondition(!due(initial))
        ledger.automatic = true
        precondition(due(initial))
        precondition(!ledger.due(now:initial,active:false,available:true,conserving:false))
        precondition(!ledger.due(now:initial,active:true,available:false,conserving:false))
        precondition(!ledger.due(now:initial,active:true,available:true,conserving:true))
        func record(_ status:Int,_ time:Date,_ adapter:ConnectionAdapter = .server) -> ConnectionEvidence {
            ConnectionEvidence(adapter,status == 200 ? .verified("test") : .failure("test"),
                               build:"fixture",detail:"",automatic:true,status:status,when:time)
        }
        ledger.append(record(200,initial))
        let later = initial.addingTimeInterval(21600)
        precondition(!due(initial) && due(later))
        ledger.append(record(429,later))
        precondition(!due(later.addingTimeInterval(899)))
        var time = later.addingTimeInterval(900)
        precondition(due(time))
        for delay in [300.0,1200.0] {
            ledger.append(record(-1009,time))
            precondition(!due(time))
            time.addTimeInterval(delay)
            precondition(due(time))
        }
        ledger.append(record(503,time))
        precondition(ledger.needsReview && !due(time.addingTimeInterval(90000)))
        let original = try JSONEncoder().encode(ledger)
        ledger = try JSONDecoder().decode(ConnectionLedger.self,from:original)
        precondition(ledger.needsReview && ledger.latest(.server)?.failed == true)
        precondition(ledger.successes[ConnectionAdapter.server.id] == initial)
        ledger.append(record(200,time))
        precondition(!ledger.needsReview && ledger.retryCount == 0)
        ledger.append(record(401,time))
        precondition(ledger.needsReview && ledger.nextAttempt == nil)
        for _ in 0..<160 { ledger.append(record(200,time,.catalog)) }
        precondition(ledger.needsReview && ledger.records.count == 150)
        print("PASS • connection registry, authentication gates, network and power suppression, throttling, retry cap, history round trip")
    }
}
