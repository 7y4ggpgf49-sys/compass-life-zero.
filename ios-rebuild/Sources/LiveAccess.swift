import SwiftUI

struct LiveAccess:View {
    @EnvironmentObject private var backend:CompassBackend
    @Environment(\.scenePhase) private var phase
    @State private var results:[AccessProbe:AccessProbe.Outcome] = [:]
    @State private var includeBank = false
    @State private var run:UUID?
    @State private var checking:AccessProbe?
    @State private var completed:Date?
    private struct Finance:Decodable { let mode:String; let bank,credit:Bool; let links:Int }
    private struct Authorization:Decodable { let authorized:Bool }
    private struct Catalog:Decodable { let models:[String] }
    private struct Accounts:Decodable {
        struct Row:Decodable {}
        let accounts:[Row]
    }

    private func reset() {
        run = nil; checking = nil; completed = nil; results = [:]; includeBank = false
    }
    private var report:String {
        let summary = AccessProbe.allCases.map { item in
            item.rawValue + " — " + (results[item]?.description ?? "Unchecked")
        }
        return (["Compass connection checks",completed?.formatted() ?? ""] + summary).joined(separator:"\n")
    }
    private func symbol(_ probe:AccessProbe) -> String {
        switch results[probe] {
        case .verified?:return "checkmark.shield.fill"
        case .failure?:return "exclamationmark.triangle"
        default:return "minus.circle"
        }
    }
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                Text(backend.isConfigured ? backend.baseURL : "Connect your private server first.").font(.caption)
                Toggle("Include a live Plaid account read",isOn:$includeBank)
                    .disabled(run != nil)
                Text("Plaid may charge for requests. Balances are discarded. No transactions, messages or events are changed. Google checks only read access.").font(.footnote)
                if run != nil {
                    ProgressView(value:Double(results.count),total:Double(AccessProbe.allCases.count))
                    Button("Cancel checks") { reset() }
                } else {
                    Button("Check connections") { results = [:]; completed = nil; run = UUID() }
                        .compassAction().disabled(!backend.isConfigured)
                }
                if let completed {
                    Text("Checked " + completed.formatted()).font(.caption)
                    ShareLink(item:report) { Label("Share status summary",systemImage:"square.and.arrow.up") }
                    Text("Includes check results only. No email addresses, server address, access tokens or balances.").font(.caption)
                }
                VStack(alignment:.leading,spacing:14) {
                    ForEach(AccessProbe.allCases) { probe in
                        HStack {
                            if checking == probe { ProgressView() }
                            else { Image(systemName:symbol(probe)).accessibilityHidden(true) }
                            VStack(alignment:.leading) {
                                Text(probe.rawValue).bold()
                                Text(checking == probe ? "Checking…" : results[probe]?.description ?? "Unchecked").font(.footnote)
                            }
                            Spacer()
                        }.accessibilityElement(children:.combine)
                    }
                }.padding().compassCard().fridayLens()
                NavigationLink("Manage server credentials") { NativeBackendSettingsScreen() }
                NavigationLink("Manage Google connections") { GoogleDesk() }
                NavigationLink("Manage bank links") { BankDesk() }
                NavigationLink("Verify Compass Cloud sign-in") { CloudDesk() }
            }.padding()
        }.background { CompassSky() }.pageIdentity("LiveAccess").navigationTitle("Live checks")
        .task(id:run) { if let run { await check(run) } }
        .onChange(of:backend.baseURL) { _,_ in reset() }
        .onChange(of:phase) { _,p in if p != .active { reset() } }
        .onDisappear { reset() }
    }
    @MainActor private func check(_ id:UUID) async {
        do {
            checking = .server
            let server:CompassBackendStatus = try await backend.post("/status")
            guard run == id,!Task.isCancelled else { return }
            guard server.chat != nil else { throw URLError(.badServerResponse) }
            results[.server] = .verified("Authenticated response")
            for probe in [AccessProbe.ai,.gmail,.calendar,.credit,.bank] {
                guard run == id,!Task.isCancelled else { return }
                checking = probe
                let result:AccessProbe.Outcome
                do { result = try await inspect(probe,server) }
                catch { result = AccessProbe.error((error as NSError).code) }
                guard run == id,!Task.isCancelled else { return }
                results[probe] = result
            }
        } catch {
            guard run == id,!Task.isCancelled else { return }
            results[.server] = AccessProbe.error((error as NSError).code)
        }
        checking = nil; completed = Date(); run = nil
    }
    @MainActor private func inspect(_ probe:AccessProbe,_ status:CompassBackendStatus) async throws -> AccessProbe.Outcome {
        switch probe {
        case .server:return .verified("Authenticated response")
        case .ai:
            guard status.chatProvider == "Groq" else {
                return .unverified(status.chat == true ? "Configured · model access untested" : "Disabled")
            }
            let catalog:Catalog = try await backend.post("/chat/models")
            return catalog.models.isEmpty ? .failure("No models available") : .verified("Groq returned its model list")
        case .gmail,.calendar:
            let access:Authorization = try await backend.post(probe == .gmail ? "/gmail/check" : "/calendar/check")
            return AccessProbe.authorization(access.authorized)
        case .credit:return .unverified(status.credit == true ? "Configured · no credit pull performed" : "Disabled")
        case .bank:
            let finance:Finance = try await backend.post("/finance/availability")
            guard finance.bank else { return .unverified("Disabled") }
            var count:Int?
            if finance.mode == "production",finance.links > 0,includeBank,!Task.isCancelled {
                let reply:Accounts = try await backend.post("/bank/balances")
                count = reply.accounts.count
            }
            return AccessProbe.bankResult(mode:finance.mode,links:finance.links,accounts:count)
        }
    }
}
