import SwiftUI

struct LiveAccess:View {
    @EnvironmentObject private var backend:CompassBackend
    @Environment(\.scenePhase) private var phase
    @State private var results:[AccessProbe:AccessProbe.Outcome] = [:]
    @State private var includeBank = false
    @State private var run:UUID?
    @State private var checking:AccessProbe?
    @State private var completed:Date?
    @State private var only:AccessProbe?
    @State private var details:[AccessProbe:String] = [:]
    @State private var backup = false
    @State private var generation = false
    @State private var repair:AccessProbe?
    @State private var last = UserDefaults.standard.dictionary(forKey:"probe.success") as? [String:Date] ?? [:]
    private struct Finance:Decodable { let mode:String; let bank,credit:Bool; let links:Int }
    private struct Authorization:Decodable { let authorized:Bool }
    private struct Catalog:Decodable { let models:[String] }
    private struct Accounts:Decodable {
        struct Row:Decodable { let name:String; let type:String }
        let accounts:[Row]
    }

    private func reset() {
        run = nil; checking = nil; completed = nil; results = [:]; details = [:]; includeBank = false; backup = false; generation = false; only = nil
    }
    private var report:String {
        let summary = AccessProbe.allCases.map { item in
            summaryLine(item)
        }
        return (["Compass connection checks",completed?.formatted() ?? ""] + summary).joined(separator:"\n")
    }
    private func summaryLine(_ item:AccessProbe) -> String {
        let outcome = results[item]?.description ?? "Unchecked"
        let prior = last[item.code]?.formatted() ?? "None recorded"
        return [item.rawValue,outcome,details[item] ?? "","Last verified check · " + prior].filter{!$0.isEmpty}.joined(separator:" · ")
    }
    private func start(_ item:AccessProbe?) {
        only = item; results = [:]; details = [:]; completed = nil; run = UUID()
    }
    @ViewBuilder private func row(_ probe:AccessProbe) -> some View {
        VStack(alignment:.leading,spacing:7) {
            Label(probe.rawValue,systemImage:symbol(probe)).bold()
            if checking == probe { ProgressView() }
            Text(summaryLine(probe)).font(.footnote)
            HStack {
                Button("Retry") { start(probe) }.disabled(run != nil || !backend.isConfigured)
                Button("Repair with Friday") { repair = probe }.disabled(run != nil)
            }.buttonStyle(.bordered)
        }.padding(.vertical,5)
    }
    @ViewBuilder private func help(_ item:AccessProbe) -> some View {
        CompassList {
            Text(summaryLine(item))
            switch item {
            case .ai,.generation,.backup:
                Text("Check model discovery, then test a synthetic reply. Keep automatic model selection for failover. Backup providers need separate consent.")
                NavigationLink("Server and model settings") { NativeBackendSettingsScreen() }
            case .server: NavigationLink("Review server connection") { NativeBackendSettingsScreen() }
            case .gmail,.calendar:
                NavigationLink("Review Google consent") { GoogleConsentView(service:item.code) }
            case .bank:
                Text("Check Plaid production access, institution support and Transactions eligibility. Link only through Plaid.")
                NavigationLink("Manage bank access") { BankDesk() }
            case .credit:
                Text("Live access needs an authorized credit feed. Manual entries do not contact a bureau.")
                NavigationLink("Manual credit tracking") { CreditLog() }
            }
        }.navigationTitle("Repair with Friday")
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
                Toggle("Test a short AI reply",isOn:$generation).disabled(run != nil)
                Text("Sends only a fixed test prompt. Uses your configured primary provider and may use quota or incur charges.").font(.caption)
                Toggle("Test OpenRouter free backup separately",isOn:$backup).disabled(run != nil)
                Text("Sends a fixed test question to the configured free backup. No history or saved information is included. This check does not enable ongoing sharing.").font(.caption)
                Toggle("Include a live Plaid account read",isOn:$includeBank)
                    .disabled(run != nil)
                Text("Plaid may charge for requests. Balances are discarded. No transactions, messages or events are changed. Google checks only read access.").font(.footnote)
                if run != nil {
                    ProgressView(value:Double(results.count),total:Double(only == nil ? AccessProbe.allCases.count : only == .server ? 1 : 2))
                    Button("Cancel checks") { reset() }
                } else {
                    Button("Check connections") { start(nil) }
                        .compassAction().disabled(!backend.isConfigured)
                }
                if let completed {
                    Text("Checked " + completed.formatted()).font(.caption)
                    ShareLink(item:report) { Label("Share status summary",systemImage:"square.and.arrow.up") }
                    Text("Includes check results only. No email addresses, server address, access tokens or balances.").font(.caption)
                }
                VStack(alignment:.leading,spacing:14) {
                    ForEach(AccessProbe.allCases) { probe in row(probe) }
                }.padding().compassCard().fridayLens()
                NavigationLink("Manage server credentials") { NativeBackendSettingsScreen() }
                NavigationLink("Manage Google connections") { GoogleDesk() }
                NavigationLink("Manage bank links") { BankDesk() }
                NavigationLink("Verify Compass Cloud sign-in") { CloudDesk() }
            }.padding()
        }.background { CompassSky() }.pageIdentity("LiveAccess").navigationTitle("Live checks")
        .navigationDestination(item:$repair) { item in help(item) }
        .task(id:run) { if let run { await check(run) } }
        .onChange(of:backend.baseURL) { _,_ in reset(); last = [:] }
        .onChange(of:phase) { _,p in if p != .active { reset() } }
        .onDisappear { reset() }
    }
    @MainActor private func check(_ id:UUID) async {
        defer { if run == id { checking = nil; completed = Date(); run = nil } }
        var server:CompassBackendStatus?
        for probe in AccessProbe.allCases {
            if let only,probe != .server && probe != only { continue }
            guard run == id,!Task.isCancelled else { return }
            checking = probe
            let start = Date()
            var codes = [String]()
            var provider:Int?
            let observe:(Int,Int?) -> Void = { code,upstream in
                provider = upstream
                codes.append("HTTP "+String(code)+(upstream.map{" · provider HTTP "+String($0)} ?? ""))
            }
            let outcome:AccessProbe.Outcome
            do {
                if probe == .server {
                    let response:CompassBackendStatus = try await backend.post("/status",observe:observe)
                    guard response.chat != nil else { throw URLError(.badServerResponse) }
                    server = response
                    outcome = .verified("Connected and authenticated")
                } else if let server {
                    outcome = try await inspect(probe,server,observe:observe)
                } else { outcome = .unverified("Blocked until private server authentication succeeds") }
            } catch is DecodingError { outcome = .failure("Incompatible response. Check backend version.") }
            catch { outcome = AccessProbe.explain((error as NSError).code,provider:provider) }
            guard run == id,!Task.isCancelled else { return }
            results[probe] = outcome
            let isAI = probe == .ai || probe == .generation
            let hint = isAI && server?.chatProvider != "Groq" && server?.chat == true ? "" : probe.guidance(server?.connectionHints?[isAI ? "groq" : probe.code])
            let latency = codes.isEmpty && provider == nil && !outcome.failed ? "" : String(Int(Date().timeIntervalSince(start)*1000))+" ms"
            details[probe] = (codes+[latency,hint]).filter{!$0.isEmpty}.joined(separator:" · ")
            if case .verified = outcome {
                last[probe.code] = Date()
                UserDefaults.standard.set(last,forKey:"probe.success")
            }
        }
    }
    @MainActor private func inspect(_ probe:AccessProbe,_ status:CompassBackendStatus,observe:@escaping (Int,Int?) -> Void) async throws -> AccessProbe.Outcome {
        switch probe {
        case .server:return .verified("Authenticated response")
        case .ai:
            guard status.chat == true else { return .unverified("Primary AI disabled") }
            guard status.chatProvider == "Groq" else { return .unverified("Catalog unsupported for this provider. Test AI response separately.") }
            let catalog:Catalog = try await backend.post("/chat/models",observe:observe)
            guard !catalog.models.isEmpty,catalog.models.allSatisfy({!$0.isEmpty}) else { return .failure("No compatible model advertised") }
            if !backend.selectedModel.isEmpty && !catalog.models.contains(backend.selectedModel) {
                return .failure("Selected model unavailable. Refresh models or choose Automatic.")
            }
            return .verified("Catalog returned "+String(catalog.models.count)+" compatible models")
        case .generation,.backup:
            let secondary = probe == .backup
            guard secondary ? status.freeBackup == true : status.chat == true else { return .unverified("Provider disabled") }
            guard secondary ? backup : generation else { return .unverified("Test off. Enable the separate reply check to verify.") }
            try Task.checkCancellation()
            var body:[String:Any] = ["question":"Reply with only COMPASS_READY"]
            if secondary { body["confirm"] = "SEND QUESTION TO FREE BACKUP" }
            else {
                body["history"] = [String]()
                if status.chatProvider == "Groq",!backend.selectedModel.isEmpty { body["groqModel"] = backend.selectedModel }
            }
            let reply:CompassChatReply = try await backend.post(secondary ? "/chat/backup" : "/chat",body:body,observe:observe)
            return AccessProbe.response(reply.answer)
        case .gmail,.calendar:
            let access:Authorization = try await backend.post(probe == .gmail ? "/gmail/check" : "/calendar/check",observe:observe)
            return AccessProbe.authorization(access.authorized)
        case .credit:return .unverified(status.credit == true ? "Configured · no credit pull performed" : "Disabled")
        case .bank:
            let finance:Finance = try await backend.post("/finance/availability",observe:observe)
            guard finance.bank else { return .unverified("Disabled") }
            var count:Int?
            if finance.mode == "production",finance.links > 0,includeBank,!Task.isCancelled {
                let reply:Accounts = try await backend.post("/bank/balances",observe:observe)
                count = reply.accounts.count
            }
            return AccessProbe.bankResult(mode:finance.mode,links:finance.links,accounts:count)
        }
    }
}
