import SwiftUI

struct FinanceMonitor:View {
    struct StateReport:Decodable {
        let mode:String
        let bank,credit,automaticBank,automaticCredit:Bool
        let links:Int
        let bankLast,creditLast:String?
    }
    @AppStorage("recovery.pause.synchronization") private var paused = false
    @EnvironmentObject private var api:CompassBackend
    @Environment(\.scenePhase) private var phase
    @AppStorage("finance.monitor.origin") private var origin = ""
    @State private var report:StateReport?
    @State private var error = ""
    @State private var busy = false
    @State private var generation = UUID()
    private var active:Bool { api.isConfigured && !origin.isEmpty && api.baseURL == origin }
    private var comparison:String? {
        let list = api.creditRecords.sorted { $0.date > $1.date }
        guard let latest = list.first,
              let prior = list.first(where: { $0.date < latest.date && $0.source == latest.source && $0.model == latest.model }) else { return nil }
        let delta = latest.score - prior.score
        return "\(latest.source) • \(latest.model) • \(latest.date)\n\(latest.score) (\(delta > 0 ? "+" : "")\(delta) since \(prior.date))"
    }
    var body:some View {
        Section("Provider monitoring") {
            Toggle("Check cached data while viewing Finances",isOn:Binding(get:{active},set:{ enabled in
                origin = enabled ? api.baseURL : ""
                generation = UUID()
                busy = false
                report = nil
            })).disabled(!api.isConfigured)
            Text("Reads your connected server every 15 minutes on this screen. New provider pulls depend on server authorization. Entries still require review before import.").font(.caption)
            Button("Check connection status") { Task { await refresh() } }.disabled(!api.isConfigured || busy)
            if let r = report {
                LabeledContent("Plaid",value:r.bank ? "\(r.mode) · \(r.links) links" : "Disabled")
                LabeledContent("Scheduled transaction sync",value:r.automaticBank ? "Hourly" : "Off")
                Text("Last bank sync • " + (r.bankLast ?? "No successful sync recorded"))
                LabeledContent("Credit feed",value:r.credit ? "Configured" : "Disabled")
                LabeledContent("Scheduled credit check",value:r.automaticCredit ? "Daily" : "Off")
                Text("Last credit sync • " + (r.creditLast ?? "No successful sync recorded"))
                if let comparison, r.credit { Text(verbatim:comparison) }
            }
            if !error.isEmpty { Text(error).font(.caption) }
        }
        .onChange(of:api.baseURL) { _,_ in
            generation = UUID(); report = nil; busy = false; error = ""; origin = ""
        }
        .task(id:active && phase == .active && !paused) {
            while active && phase == .active && !paused && !Task.isCancelled {
                await refresh()
                do { try await Task.sleep(for:.seconds(900)) } catch { return }
            }
        }
    }
    private func refresh() async {
        guard !busy,phase == .active,api.isConfigured else { return }
        let ticket = generation, host = api.baseURL
        busy = true
        defer { if ticket == generation { busy = false } }
        do {
            let status:StateReport = try await api.post("/finance/availability")
            guard ticket == generation,host == api.baseURL,!Task.isCancelled else { return }
            report = status
            error = ""
            if active { try await api.cachedFinancialRecords(bank:status.bank && status.links > 0,credit:status.credit) }
        } catch {
            if ticket == generation && !Task.isCancelled { self.error = "Check the updated server and authorization. "+error.localizedDescription }
        }
    }
}
