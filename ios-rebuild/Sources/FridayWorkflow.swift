import Foundation
import SwiftData

extension FridayActions {
    /// Validate the entire request before any write. Reports read a fresh context
    /// after FridayBatch verifies the saved IDs, dependencies and edited values.
    func workflow(_ input:String,db:ModelContext) async throws -> String? {
        let line = FridayRegistry.normalized(input)
        let prefix = "run workflow "
        guard line.lowercased().hasPrefix(prefix) else { return nil }
        let parts = FridayAdvisor.clauses(String(line.dropFirst(prefix.count)))
        let help = "Use two to fifteen steps. Put local changes first, then checks. Try run workflow add task Read then prioritize it then list urgent tasks."
        guard parts.count >= 2 else { return help }
        var writes:[String] = []
        var reports:[(FridayRegistry.Area,Bool)] = []
        for part in parts {
            if let request = FridayRegistry.resolve(part) {
                let area:FridayRegistry.Area
                switch request {
                case .summary(let value),.secondary(let value): area = value
                default: return help
                }
                guard [.tasks,.goals,.workflows,.focus,.navigation].contains(area) else {
                    return "Request private data and external services separately. No workflow steps ran."
                }
                reports.append((area,request == .secondary(area)))
            } else {
                guard reports.isEmpty else { return help }
                writes.append(part)
            }
        }
        guard !reports.isEmpty else { return help }
        let steps:[SpokenAction]
        if writes.count == 1 {
            guard let action = SpokenAction.parse(writes[0]) else { return help }
            steps = [action]
        } else if !writes.isEmpty {
            guard let parsed = VoiceJournal.batch(writes.joined(separator:" then ")), parsed.count == writes.count else { return help }
            steps = parsed
        } else { steps = [] }
        let container = db.container
        let batch = steps.isEmpty ? nil : try FridayBatch(commands:steps,in:container)
        let independent = FridayAuthority.current.permits(steps)
        let checks = reports
        let run:@MainActor () async throws -> String = {
            try Task.checkCancellation()
            var result:[String] = []
            if let batch { result.append(try batch.apply(in:container,independent:independent)) }
            let snapshot = ModelContext(container)
            for (area,extra) in checks {
                do { result.append(try FridayRegistry.report(area,extra:extra,db:snapshot)) }
                catch { result.append("Couldn’t check \(area.rawValue). " + error.localizedDescription) }
            }
            return result.joined(separator:"\n")
        }
        if let batch,!independent {
            let summary = checks.map { $0.0.rawValue }.joined(separator:", ")
            return proposeRegistry("After saving, check " + summary + ".\n" + batch.preview(listen:true),perform:run)
        }
        return try await run()
    }
}
