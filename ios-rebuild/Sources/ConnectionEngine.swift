import SwiftUI
import SwiftData
import Network
import CryptoKit
import EventKit
import UserNotifications

/// The sole owner of durable connection check state. Reads use CompassBackend,
/// which supplies the Keychain credential and rejects redirects and stale responses.
@MainActor final class ConnectionEngine:ObservableObject {
    static let shared = ConnectionEngine()
    @Published private(set) var ledger = ConnectionLedger()
    @Published private(set) var running = false
    @Published private(set) var notice = ""
    @Published private(set) var network = "Unknown"
    private var scope:URL?
    private var readable = false
    private var cycle = UUID()
    private var work:Task<Void,Never>?
    private var monitor:NWPathMonitor?
    private var epoch = UUID()
    private var reachable = false
    private var active = false
    private var backend:CompassBackend?
    private let queue = DispatchQueue(label:"compass.connection.path",qos:.utility)
    private var build:String {
        let info = Bundle.main.infoDictionary
        return (info?["CFBundleShortVersionString"] as? String ?? "?")+" ("+(info?["CFBundleVersion"] as? String ?? "?")+")"
    }

    func latest(_ adapter:ConnectionAdapter) -> ConnectionEvidence? { ledger.latest(adapter) }
    private func account(_ api:CompassBackend) -> URL? {
        guard !api.baseURL.isEmpty,let key = CompassKeychain.read(), !key.isEmpty else { return nil }
        let bytes = Data((api.baseURL+"\u{0}"+key).utf8)
        let id = SHA256.hash(data:bytes).map { String(format:"%02x",$0) }.joined()
        return DeviceEnvelope.file("connection-"+id)
    }
    func load(_ api:CompassBackend) {
        backend = api
        let url = account(api)
        guard url != scope || !readable else { return }
        stop()
        scope = url
        ledger = ConnectionLedger()
        readable = false
        notice = ""
        guard let url else {
            notice = api.baseURL.isEmpty ? "Connect your private server for remote checks." : "Unlock the iPhone and check Keychain access. Keep your original signing team and app identifier."
            return
        }
        do {
            let prior = try DeviceEnvelope.load(ConnectionLedger.self,from:url)
            var saved = prior ?? ConnectionLedger()
            guard saved.schema == 1 else { throw CocoaError(.fileReadCorruptFile) }
            // Older releases kept a date-only map, cleared on account changes.
            // Retain historical dates but never promote them to a current pass.
            let prefs = UserDefaults.standard
            if let old = prefs.dictionary(forKey:"probe.success") as? [String:Date] {
                for adapter in ConnectionAdapter.allCases {
                    guard let probe = adapter.probe, let date = old[probe.code] else { continue }
                    saved.successes[adapter.id] = max(saved.successes[adapter.id] ?? .distantPast,date)
                }
                try DeviceEnvelope.save(saved,to:url)
                prefs.removeObject(forKey:"probe.success")
            }
            ledger = saved
            readable = true
        } catch { notice = "Check history unavailable. Preserved without overwriting. Unlock and retry." }
    }
    private func save(_ value:ConnectionLedger) {
        guard let scope,readable else { return }
        do {
            try DeviceEnvelope.save(value,to:scope)
            ledger = value
            notice = ""
        } catch {
            notice = "Unable to save check history. Automatic checks suspended. Unlock and retry."
            readable = false
            stop()
        }
    }
    func record(_ probe:AccessProbe,result:AccessProbe.Outcome,detail:String,status:Int?,api:CompassBackend,automatic:Bool = false) {
        guard let adapter = ConnectionAdapter.allCases.first(where:{$0.probe == probe}),
              let scope, scope == account(api),readable else { return }
        var next = ledger
        let check = ConnectionEvidence(adapter,result,build:build,detail:detail,automatic:automatic,status:status)
        next.append(check)
        save(next)
    }
    func setAutomatic(_ enabled:Bool,api:CompassBackend) {
        load(api)
        guard readable else { return }
        stop()
        var next = ledger
        next.automatic = enabled
        save(next)
        if enabled { consider() }
    }
    func setCatalog(_ enabled:Bool,api:CompassBackend) {
        load(api)
        guard readable else { return }
        if !enabled { stop() }
        var next = ledger
        next.includeCatalog = enabled
        save(next)
        consider()
    }
    func stop() {
        work?.cancel()
        work = nil
        cycle = UUID()
        running = false
    }
    func accountChanged() {
        stop()
        if ledger.automatic {
            var disabled = ledger
            disabled.automatic = false
            disabled.includeCatalog = false
            save(disabled)
        }
    }
    func detach() {
        stop()
        active = false
        backend = nil
        epoch = UUID()
        monitor?.cancel()
        monitor = nil
        reachable = false
        network = "Unknown"
        scope = nil
        readable = false
        ledger = ConnectionLedger()
    }
    /// Only while the unlocked app is active. Never initiates account links,
    /// chat generation, finance reads, consent prompts or remote mutations.
    func attach(_ api:CompassBackend) {
        load(api)
        active = true
        guard monitor == nil else { consider(); return }
        let token = UUID()
        epoch = token
        let source = NWPathMonitor()
        source.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let constrained = path.isConstrained
            Task { @MainActor [weak self] in
                guard let self, self.epoch == token else { return }
                self.network = online ? (constrained ? "Low Data Mode" : "Path available") : "Offline"
                self.reachable = online && !constrained
                self.consider()
            }
        }
        monitor = source
        source.start(queue:queue)
    }
    private var conserving:Bool {
        let info = ProcessInfo.processInfo
        return info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
    }
    private var allowed:Bool {
        active && Stability.Service.synchronization.enabled && UIApplication.shared.applicationState == .active &&
            UIApplication.shared.isProtectedDataAvailable && readable && reachable && !conserving
    }
    func consider() {
        guard let backend, allowed, ledger.automatic, !ledger.needsReview else { stop(); return }
        guard work == nil else { return }
        let token = UUID()
        cycle = token
        work = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.cycle == token { self.running = false; self.work = nil }
            }
            // One foreground check plus three bounded backoff retries.
            for _ in 0..<4 {
                let delay = max(0,self.ledger.nextAttempt?.timeIntervalSinceNow ?? 0)
                guard delay <= 1201 else { break }
                do { try await Task.sleep(for:.seconds(max(1,delay))) } catch { return }
                guard self.cycle == token,self.allowed,self.scope == self.account(backend),
                      self.ledger.due(now:Date(),active:self.active,available:self.reachable,conserving:self.conserving) else { break }
                self.running = true
                await self.testServer(backend)
                guard self.cycle == token else { return }
                self.running = false
                if self.latest(.server)?.retryable != true || self.ledger.needsReview { break }
            }
        }
    }
    private func testServer(_ api:CompassBackend) async {
        let start = ProcessInfo.processInfo.systemUptime
        var http:Int?
        var result:AccessProbe.Outcome
        var catalog = false
        do {
            let status:CompassBackendStatus = try await api.post("/status",observe:{ code,_ in http = code })
            guard status.chat != nil else { throw URLError(.badServerResponse) }
            result = .verified("Connected and authenticated")
            catalog = status.chat == true && status.chatProvider == "Groq"
        } catch {
            let code = (error as NSError).code
            http = http ?? code
            result = AccessProbe.explain(code,provider:nil)
        }
        guard !Task.isCancelled,allowed else { return }
        let latency = Int((ProcessInfo.processInfo.systemUptime-start)*1000)
        let prefix = http.map { ($0 < 0 ? "Network " : "HTTP ")+String($0)+" · " } ?? ""
        record(.server,result:result,detail:prefix+String(latency)+" ms",status:http,api:api,automatic:true)
        guard result.failed == false,ledger.includeCatalog,allowed,!Task.isCancelled else { return }
        guard catalog else {
            record(.ai,result:.unverified("Groq is not the active provider"),detail:"",status:nil,api:api,automatic:true)
            return
        }
        let began = ProcessInfo.processInfo.systemUptime
        var code:Int?
        var provider:Int?
        let models:AccessProbe.Outcome
        do {
            models = try await Self.catalog(api,observe:{ code = $0; provider = $1 })
        } catch {
            code = code ?? (error as NSError).code
            models = AccessProbe.explain((error as NSError).code,provider:provider)
        }
        guard !Task.isCancelled,allowed else { return }
        let ms = Int((ProcessInfo.processInfo.systemUptime-began)*1000)
        let detail = [code.map { "Status "+String($0) },provider.map { "Provider "+String($0) },String(ms)+" ms"].compactMap{$0}.joined(separator:" · ")
        record(.ai,result:models,detail:detail,status:code,api:api,automatic:true)
    }
    static func catalog(_ api:CompassBackend,observe:@escaping (Int,Int?) -> Void) async throws -> AccessProbe.Outcome {
        struct Catalog:Decodable { let models:[String] }
        let catalog:Catalog = try await api.post("/chat/models",observe:observe)
        guard !catalog.models.isEmpty,catalog.models.allSatisfy({!$0.isEmpty}) else { return .failure("No compatible model advertised") }
        if !api.selectedModel.isEmpty && !catalog.models.contains(api.selectedModel) {
            return .failure("Selected model unavailable. Refresh models or choose Automatic.")
        }
        return .verified("Catalog returned "+String(catalog.models.count)+" compatible models")
    }
}

struct ConnectionLifecycle:ViewModifier {
    @EnvironmentObject private var backend:CompassBackend
    @Environment(\.scenePhase) private var phase
    @AppStorage("recovery.pause.synchronization") private var paused = false
    @MainActor private func update() {
        if phase == .active && !paused && !ProcessInfo.processInfo.arguments.contains("-FridayCheck") {
            ConnectionEngine.shared.attach(backend)
        } else { ConnectionEngine.shared.detach() }
    }
    func body(content:Content) -> some View {
        content
            .onAppear { update() }
            .onDisappear { ConnectionEngine.shared.detach() }
            .onChange(of:phase) { _,_ in update() }
            .onChange(of:paused) { _,_ in update() }
            .onChange(of:backend.connectionID) { _,_ in
                ConnectionEngine.shared.accountChanged()
                update()
            }
            .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in ConnectionEngine.shared.consider() }
            .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in ConnectionEngine.shared.consider() }
    }
}
