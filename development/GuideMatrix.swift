import Foundation

/// Exercise the real, generated inventory without opening real accounts.
@main enum GuideMatrix {
    static func main() throws {
        let data = try Data(contentsOf:URL(fileURLWithPath:"Sources/VerificationInventory.json"))
        let rows = VerificationCatalog.supplemental() + (try JSONDecoder().decode([VerificationItem].self,from:data))
        let index = Dictionary(uniqueKeysWithValues:rows.map { ($0.id,$0) })
        var ledger = VerificationLedger()
        try ledger.install(rows,build:"old")
        let encoded = try JSONEncoder().encode(ledger)
        var restored = try JSONDecoder().decode(VerificationLedger.self,from:encoded)
        precondition(restored.guidance == nil)
        let pending = Set(LifeSchema.fields.map { "life."+$0.id })
        let ids = rows.filter { $0.kind == "Workspace" }.map(\.id)
        let selected = Set(rows.filter { $0.kind == "Button" }.prefix(5).map(\.id))
        let routes = Set(rows.filter { $0.kind == "Workspace" }.compactMap(\.route))
        for route in routes {
            let scoped = GuideSession(mode:.workspace,route:route)
            let q = scoped.queue(rows,ledger:ledger,setup:[:])
            precondition(q.contains("workspace:"+String(route)) && q.allSatisfy { index[$0]?.route == route })
        }
        var base = [String]()
        for mode in GuideMode.allCases {
            let s = GuideSession(mode:mode,selection:mode == .custom ? selected : [],route:1)
            let order = s.queue(rows,ledger:ledger,setup:[:])
            precondition(order == s.queue(rows,ledger:ledger,setup:[:]))
            precondition(Set(order).count == order.count)
            switch mode {
            case .all:base = order
            case .automatic:precondition(Set(order) == Set(VerificationCatalog.probes.keys.map { "auto."+$0 }))
            case .failures:precondition(order.isEmpty)
            case .custom:precondition(Set(order) == selected)
            case .interview:precondition(Set(order) == pending)
            default:precondition(!order.isEmpty)
            }
            print(mode.rawValue,order.count)
        }
        precondition(Set(ids).isSubset(of:Set(base)))
        for adapter in ConnectionAdapter.allCases {
            guard let first = base.firstIndex(of:adapter.id) else { fatalError("Missing adapter") }
            precondition(!base.prefix(first).contains { $0.hasPrefix(adapter.id+".") })
        }
        for role in CrewRole.catalog { precondition(base.contains("crew."+role.id)) }
        var session = GuideSession()
        session.current = base.first
        session.advance(deferItem:true)
        session.current = base[1]
        session.paused = true
        ledger.guidance = session
        restored = try JSONDecoder().decode(VerificationLedger.self,from:JSONEncoder().encode(ledger))
        try restored.install(rows,build:"new")
        restored.guidance?.migrate("new")
        precondition(restored.guidance?.current == session.current && restored.guidance?.deferred == session.deferred)
        precondition(restored.history.isEmpty)
        print("PASS •",routes.count,"declared routes,",GuideMode.allCases.count,"modes, default agents, adapter precedence, session migration without false passes")
    }
}
