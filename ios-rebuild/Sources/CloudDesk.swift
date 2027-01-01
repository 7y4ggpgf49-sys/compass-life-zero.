import SwiftUI
import SwiftData

private struct CloudFailure: LocalizedError {
    let errorDescription: String?
    init(_ text:String) { errorDescription = text }
}

@MainActor
private final class CloudAccount: ObservableObject {
    struct Job: Decodable, Identifiable {
        let id: UUID
        let kind, run_at, status: String
        let repeat_minutes, priority: Int
        let zone: String?
    }
    struct Delivery: Decodable, Identifiable {
        let job_id: UUID
        let kind, created_at: String
        let read_at: String?
        var id: UUID { job_id }
    }
    struct Slot: Decodable {
        let slot: Int
        let revision: UUID
        let ciphertext: String?
    }
    private struct Login: Decodable {
        struct User: Decodable { let id: UUID; let email: String? }
        let user: User?
        let access_token: String?
        let refresh_token: String?
        let expires_in, expires_at: TimeInterval?
    }
    private var token = ""
    private var epoch = UUID()
    @Published private(set) var user: UUID?
    @Published var jobs = [Job]()
    @Published var inbox = [Delivery]()
    @Published var slots: [Slot]?
    @Published var status = ""
    @Published var busy = false
    @Published var automatic = false
    @Published var delivery = false
    @Published var slot = 1
    @Published var checked = ""
    private let session = URLSession(configuration:.ephemeral,delegate:BackendRedirectPolicy(),delegateQueue:nil)
    private let root = "https://pnpmgmmblohrsxgpkazn.supabase.co"
    private let publishable = "sb_publishable_JFLOJw8hdMEuIMGS16M5uA_dNyzfuN_"
    private let table = "/rest/v1/compass_native_slots"
    var current: Slot? { slots?.first { $0.slot == slot } }

    @Published private(set) var identity = ""
    private var credential: CloudSession?
    private let prefs = UserDefaults.standard
    private var remembers: Bool { !prefs.bool(forKey:"cloud.session.disabled") }

    private func forget() throws {
        // Fail closed even if the Keychain is temporarily unavailable.
        prefs.set(false,forKey:"cloud.session.saved")
        try CloudSessionStore.write(nil)
    }

    func changePersistence(_ enabled:Bool) {
        prefs.set(!enabled,forKey:"cloud.session.disabled")
        do {
            if enabled, let credential { try persist(credential) }
            else { try forget() }
            status = enabled ? "Remember sign-in enabled." : "Saved sign-in removed from this iPhone."
        } catch { status = "Keychain unavailable. Unlock the phone and try again." }
    }

    private func persist(_ record:CloudSession) throws {
        prefs.set(false,forKey:"cloud.session.saved")
        try CloudSessionStore.write(record)
        prefs.set(true,forKey:"cloud.session.saved")
    }

    private func activate(_ record:CloudSession) {
        credential = record
        token = record.access
        identity = record.email
        if user != record.account {
            user = record.account
            slot = max(1,min(3,prefs.integer(forKey:"cloud.slot." + record.account.uuidString)))
        }
    }

    private func install(_ reply:Login, expected:UUID? = nil) throws -> String {
        guard let account = reply.user, let access = reply.access_token, !access.isEmpty,
              expected == nil || account.id == expected else {
            throw CloudFailure("Could not verify the cloud account. Sign in again.")
        }
        let record = CloudSession(origin:root,account:account.id,email:account.email ?? "",
            access:access,refresh:reply.refresh_token ?? "",
            expiry:reply.expires_at.map { Date(timeIntervalSince1970:$0) } ?? Date().addingTimeInterval(reply.expires_in ?? 3600))
        guard record.valid(for:root,account:expected) else {
            try forget()
            throw CloudFailure("No renewable session returned. Sign in again.")
        }
        if remembers {
            do { try persist(record) }
            catch {
                expireLocal()
                throw CloudFailure("Cannot save this session. Unlock your iPhone or turn off remembering and sign in again.")
            }
        }
        activate(record)
        return remembers ? "Signed in on this iPhone." : "Signed in for this screen."
    }

    func resume() {
        guard !busy, user == nil, remembers, prefs.bool(forKey:"cloud.session.saved") else { return }
        run {
            guard let saved = try CloudSessionStore.read(), saved.valid(for:self.root) else {
                throw CloudFailure("Saved sign-in unavailable. Sign in again.")
            }
            if saved.needsRefresh() { try await self.renew(saved) }
            else { self.activate(saved) }
            return "Sign-in restored. Backup changes still need your approval."
        }
    }

    private func renew(_ saved:CloudSession) async throws {
        let data = try await request("/auth/v1/token?grant_type=refresh_token","POST",
            ["refresh_token":saved.refresh],login:true)
        _ = try install(JSONDecoder().decode(Login.self,from:data),expected:saved.account)
    }

    private func expireLocal() {
        credential = nil; token = ""; user = nil; identity = ""
        slots = nil; jobs = []; inbox = []; automatic = false; delivery = false
    }
    private func expire() throws -> Never {
        expireLocal()
        try forget()
        throw CloudFailure("Cloud access expired. Sign in again.")
    }

    func lock() {
        credential = nil; identity = ""
        epoch = UUID(); token = ""; user = nil
        automatic = false; delivery = false; busy = false
        slots = nil; checked = ""; jobs = []; inbox = []; status = ""
    }
    func run(_ operation:@escaping @MainActor () async throws -> String) {
        guard !busy else { return }
        let id = epoch
        busy = true
        status = "Working…"
        Task {
            guard epoch == id else { return }
            defer { if epoch == id { busy = false } }
            do {
                let result = try await operation()
                if id == epoch { status = result }
            } catch {
                if id == epoch { automatic = false; delivery = false; status = error.localizedDescription }
            }
        }
    }

    @discardableResult
    private func request(_ path:String,_ method:String = "GET",_ body:[String:Any]? = nil,login:Bool = false, recoveryToken: String? = nil, retry:Bool = true) async throws -> Data {
        let id = epoch
        guard let url = URL(string:root + path), login || user != nil else { throw CloudFailure("Sign in again.") }
        if !login, retry, let credential, credential.needsRefresh() {
            try await renew(credential)
        }
        var r = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:30)
        r.httpMethod = method
        r.setValue(publishable,forHTTPHeaderField:"apikey")
        if let recoveryToken {
            r.setValue("Bearer " + recoveryToken,forHTTPHeaderField:"Authorization")
        } else if !login {
            r.setValue("Bearer " + token,forHTTPHeaderField:"Authorization")
            r.setValue("return=representation",forHTTPHeaderField:"Prefer")
        }
        if let body {
            r.setValue("application/json",forHTTPHeaderField:"Content-Type")
            r.httpBody = try JSONSerialization.data(withJSONObject:body)
        }
        let (data,response) = try await session.data(for:r)
        guard epoch == id else { throw CancellationError() }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200...299).contains(http.statusCode) else {
            if path.hasSuffix("grant_type=refresh_token") {
                let json = (try? JSONSerialization.jsonObject(with:data)) as? [String:Any]
                if CloudSession.revoked(http.statusCode,code:json?["error_code"] as? String ?? json?["error"] as? String) {
                    try expire()
                }
            } else if !login, http.statusCode == 401 {
                guard retry, let credential else { try expire() }
                try await renew(credential)
                return try await request(path,method,body,retry:false)
            }
            throw CloudFailure("Cloud request failed (\(http.statusCode)). Check sign-in and server setup. Refresh before retrying changes.")
        }
        return data
    }

    func sendRecovery(_ email: String) async throws -> String {
        guard user == nil, email.contains("@") else { throw CloudFailure("Enter your account email.") }
        try await request("/auth/v1/recover","POST",["email":email],login:true)
        return "If the account exists, check your email for a recovery code."
    }

    func recoverPassword(email: String, code: String, password: String) async throws -> String {
        guard user == nil, email.contains("@"), VaultSyncPolicy.validCode(code), password.count >= 8 else {
            throw CloudFailure("Enter your email, recovery code and a new password of at least eight characters.")
        }
        let data = try await request("/auth/v1/verify","POST",
            ["type":"recovery","email":email,"token":code],login:true)
        let reset = try JSONDecoder().decode(Login.self,from:data)
        guard let access = reset.access_token, !access.isEmpty,
              reset.user?.email?.lowercased() == email.lowercased() else {
            throw CloudFailure("Recovery verification failed. Request a fresh code.")
        }
        // Keep the recovery session separate from the signed-in cloud session.
        let attempt = epoch
        do {
            try await request("/auth/v1/user","PUT",["password":password],login:true,recoveryToken:access)
        } catch {
            if attempt == epoch {
                _ = try? await request("/auth/v1/logout?scope=local","POST",login:true,recoveryToken:access)
            }
            throw error
        }
        _ = try? await request("/auth/v1/logout?scope=local","POST",login:true,recoveryToken:access)
        return "Password changed. Sign in with the new password. Your native encryption key is unchanged."
    }

    func sendSignInCode(_ email:String) async throws -> String {
        guard user == nil, email.contains("@") else { throw CloudFailure("Enter your account email.") }
        try await request("/auth/v1/otp","POST",["email":email,"create_user":false],login:true)
        return "Check your email for the sign-in code. Use only a code you requested."
    }

    func verifySignInCode(_ email:String,_ code:String) async throws -> String {
        guard user == nil, VaultSyncPolicy.validCode(code) else { throw CloudFailure("Check your sign-in code.") }
        let data = try await request("/auth/v1/verify","POST",["type":"email","email":email,"token":code],login:true)
        let reply = try JSONDecoder().decode(Login.self,from:data)
        guard let access = reply.access_token, !access.isEmpty, let account = reply.user,
              account.email?.lowercased() == email.lowercased() else {
            throw CloudFailure("This code could not verify the selected account.")
        }
        return try install(reply)
    }

    func revokeOthers() async throws -> String {
        try await request("/auth/v1/logout?scope=others","POST")
        return "Other cloud refresh sessions revoked. Existing access tokens can remain active until expiry."
    }

    func signIn(_ email:String,_ password:String,signup:Bool) async throws -> String {
        let data = try await request(signup ? "/auth/v1/signup" : "/auth/v1/token?grant_type=password","POST",["email":email,"password":password],login:true)
        let login = try JSONDecoder().decode(Login.self,from:data)
        guard login.access_token != nil, login.user != nil else { return "Check your email for confirmation, then sign in." }
        return try install(login)
    }
    func logout() async throws -> String {
        let access = token
        expireLocal()
        try forget()
        do {
            try await request("/auth/v1/logout?scope=local","POST",login:true,recoveryToken:access)
            return "Signed out."
        } catch { return "Signed out locally. Server revocation could not be confirmed." }
    }
    func verifyIdentity() async throws -> String {
        let data = try await request("/auth/v1/user")
        let profile = try JSONDecoder().decode(Login.User.self,from:data)
        guard user == profile.id else { try expire() }
        return "Account verified by Compass Cloud at " + Date.now.formatted()
    }
    func review() async throws -> String {
        let data = try await request(table + "?select=slot,revision&order=slot.asc")
        slots = try JSONDecoder().decode([Slot].self,from:data)
        return "Reviewed \(slots?.count ?? 0) of 3 recovery slots."
    }
    func read(expectedCipher:String? = nil) async throws -> LocalSnapshot {
        guard let current else { throw CloudFailure("Review a saved slot first.") }
        let bytes = try await request(table + "?slot=eq.\(slot)&revision=eq.\(current.revision)&select=slot,revision,ciphertext")
        let rows = try JSONDecoder().decode([Slot].self,from:bytes)
        guard rows.count == 1, let row = rows.first, row.slot == slot, row.revision == current.revision,
              let cipher = row.ciphertext, expectedCipher == nil || expectedCipher == cipher,
              let sealed = Data(base64Encoded:cipher) else { throw CloudFailure("Remote copy changed. Review slots again.") }
        return try LocalSnapshot.open(sealed)
    }
    func upload(_ db:ModelContext) async throws -> String {
        guard let user, slots != nil else { throw CloudFailure("Review the remote slots first.") }
        let previous = current
        if previous != nil { _ = try await read() }
        let cipher = try LocalSnapshot.export(db).base64EncodedString()
        guard cipher.count <= 8000000 else { throw CloudFailure("Backup exceeds 6 MB. Use offline recovery.") }
        let revision = UUID()
        var body:[String:Any] = ["ciphertext":cipher,"revision":revision.uuidString]
        let data: Data
        if let previous {
            data = try await request(table+"?slot=eq.\(slot)&revision=eq.\(previous.revision)&select=slot,revision","PATCH",body)
        } else {
            body["slot"] = slot; body["user_id"] = user.uuidString
            data = try await request(table+"?select=slot,revision","POST",body)
        }
        guard try JSONDecoder().decode([Slot].self,from:data).first?.revision == revision else {
            throw CloudFailure("The remote slot changed. Review it before retrying.")
        }
        slots?.removeAll { $0.slot == slot }
        slots?.append(Slot(slot:slot,revision:revision,ciphertext:nil))
        checked = ""
        _ = try await read(expectedCipher:cipher)
        checked = Date.now.formatted()
        return "Uploaded and verified slot \(slot)."
    }
    func remove() async throws -> String {
        guard let current else { throw CloudFailure("Review slots first.") }
        automatic = false
        let result = try await request(table+"?slot=eq.\(slot)&revision=eq.\(current.revision)&select=slot,revision","DELETE")
        guard try JSONDecoder().decode([Slot].self,from:result).first?.revision == current.revision else { throw CloudFailure("Copy changed. Review again.") }
        checked = ""
        return try await review()
    }
    func refresh() async throws -> String {
        let data = try await request("/rest/v1/compass_jobs?select=id,kind,run_at,status,repeat_minutes,priority,zone&order=status.desc,run_at.asc&limit=100")
        jobs = try JSONDecoder().decode([Job].self,from:data)
        let mail = try await request("/rest/v1/compass_inbox?select=job_id,kind,created_at,read_at&order=created_at.desc&limit=100")
        inbox = try JSONDecoder().decode([Delivery].self,from:mail)
        return "\(jobs.count) jobs • \(inbox.filter{$0.read_at == nil}.count) unread"
    }
    func acknowledge(_ item:Delivery) async throws -> String {
        try await request("/rest/v1/compass_inbox?job_id=eq.\(item.id)&read_at=is.null","PATCH",["read_at":Date.now.ISO8601Format()])
        return try await refresh()
    }
    func schedule(_ job:Job?,kind:String,time:Date,minutes:Int,priority:Int,remove:Bool) async throws -> String {
        guard let user, remove || time > Date.now else { throw CloudFailure("Choose a future time.") }
        var body:[String:Any] = ["run_at":time.ISO8601Format(),"repeat_minutes":minutes,"priority":priority,"zone":NSNull()]
        if minutes > 0 { body["zone"] = TimeZone.current.identifier }
        let path = "/rest/v1/compass_jobs"
        if let job {
            func escaped(_ value:String) -> String { value.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? "" }
            let zone = job.zone.map { "eq." + escaped($0) } ?? "is.null"
            let filter = "?id=eq.\(job.id)&status=eq.queued&run_at=eq.\(escaped(job.run_at))&priority=eq.\(job.priority)&repeat_minutes=eq.\(job.repeat_minutes)&zone=\(zone)"
            let result = try await request(path+filter,remove ? "DELETE" : "PATCH",remove ? nil : body)
            guard let rows = try JSONSerialization.jsonObject(with:result) as? [[String:Any]], !rows.isEmpty else { throw CloudFailure("Schedule changed. Refresh first.") }
        } else {
            body["user_id"] = user.uuidString; body["kind"] = kind
            try await request(path,"POST",body)
        }
        return try await refresh()
    }
}

struct CloudDesk: View {
    @StateObject private var cloud = CloudAccount()
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var db
    @EnvironmentObject private var voice: CompassVoice
    @AppStorage("cloud.session.disabled") private var forgetOnExit = false
    @AppStorage("cloud.session.saved") private var saved = false
    @State private var email = ""
    @State private var password = ""
    @State private var action = ""
    @State private var selected: CloudAccount.Job?
    @AppStorage("cloud.schedule.kind") private var kind = "briefing"
    @AppStorage("cloud.schedule.priority") private var priority = 1
    @AppStorage("cloud.schedule.minutes") private var minutes = 0
    @State private var when = Date().addingTimeInterval(3600)
    @State private var verifyDaily = false
    @State private var lastCheck: Date?
    @State private var preview: LocalSnapshot?
    @Query(sort:\CompassTask.dueDate) private var tasks: [CompassTask]
    @Query private var goals: [CompassGoal]
    private func report(_ kind:String) -> String {
        let due = tasks.filter { !$0.isComplete && $0.dueDate < Calendar.current.startOfDay(for:Date.now).addingTimeInterval(86400) }
        if kind == "review" { return "Open goals\n" + goals.filter { !$0.isComplete }.prefix(10).map(\.title).joined(separator:"\n") }
        let titles = due.prefix(10).map(\.title).joined(separator:"\n")
        return (kind == "briefing" ? "\(goals.filter{!$0.isComplete}.count) open goals. " : "") + "\(due.count) tasks due through today.\n" + titles
    }
    var body: some View {
        CompassForm {
            Text(cloud.status).accessibilityLabel("Cloud status " + cloud.status)
            Toggle("Remember cloud sign-in on this iPhone",isOn:Binding(
                get:{ !forgetOnExit },set:{ cloud.changePersistence($0) }))
            if cloud.user == nil { login } else {
                Section("Signed in • " + cloud.identity) {
                    Button("Sign out") { cloud.run { try await cloud.logout() } }
                    Button("Revoke other cloud sessions",role:.destructive) {
                        action = "Revoke other cloud sessions? This phone stays signed in. Other access tokens may work until expiry."
                    }
                    Button("Lock and forget this session") { lock(); cloud.changePersistence(false) }
                    Button("Verify cloud identity now") { cloud.run { try await cloud.verifyIdentity() } }
                    Button("Run diagnostics") {
                        preview = nil; cloud.checked = ""; cloud.automatic = false
                        cloud.run {
                            let start = Date()
                            let summary = try await cloud.refresh()
                            let result = try await cloud.review()
                            return "\(summary). \(result) Queue, inbox and recovery reachable in \(Int(-start.timeIntervalSinceNow*1000)) ms."
                        }
                    }
                }
                backup
                schedules
                inbox
            }
        }.disabled(cloud.busy).pageIdentity("CloudDesk").navigationTitle("Compass Cloud")
        .confirmationDialog(action,isPresented:Binding(get:{!action.isEmpty},set:{if !$0 {action = ""}}),titleVisibility:.visible) {
            Button("Confirm",role:action.hasPrefix("Delete") || action.hasPrefix("Cancel") || action.hasPrefix("Revoke") ? .destructive : nil) { perform(action) }
        }.onDisappear { lock() }
        .onChange(of:phase) { _,value in if value == .background { lock() } else if value == .active { cloud.resume() } }
        .onChange(of:cloud.user) { _,value in if value == nil { reset() } }
        .task {
            cloud.resume()
            var ticks = 0
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(60)) } catch { return }
                guard phase == .active, cloud.user != nil, !cloud.busy else { continue }
                ticks += 1
                let upload = cloud.automatic && ticks % 5 == 0
                let check = verifyDaily && !(lastCheck.map { Calendar.current.isDateInToday($0) } ?? false)
                guard cloud.delivery || upload || check else { continue }
                cloud.run {
                    var results = [String]()
                    if cloud.delivery { results.append(try await cloud.refresh()) }
                    if upload { preview = nil; results.append(try await cloud.upload(db)) }
                    if check { results.append(try await verify()) }
                    return results.joined(separator:" • ")
                }
            }
        }
    }
    private var login: some View {
        Section("Compass Cloud account") {
            Text("Uses the Compass Supabase project. Credentials are sent only to its sign-in service. Remembered sessions use the device Keychain. Passwords and codes are never saved.")
            if saved && !forgetOnExit { Button("Retry saved sign-in") { cloud.resume() } }
            TextField("Email",text:$email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField("Password",text:$password)
            Button("Sign in") { authenticate(false) }
            Button("Create account") { action = "Create a cloud account for \(email)?" }
            CloudCodeSignIn(cloud:cloud,email:email.trimmingCharacters(in:.whitespacesAndNewlines),password:$password)
            PasswordRecovery(cloud:cloud,email:email.trimmingCharacters(in:.whitespacesAndNewlines))
            NavigationLink("Manage native recovery key") { NativeVaultSettingsScreen() }
        }
    }
    private func authenticate(_ create:Bool) {
        let secret = password
        password = ""
        cloud.run { try await cloud.signIn(email,secret,signup:create) }
    }
    private func reset() {
        password = ""; preview = nil; verifyDaily = false; lastCheck = nil
        action = ""; selected = nil; cloud.slot = 1
    }
    private func lock() { if cloud.busy && voice.speaking { voice.stop() }; cloud.lock(); reset() }
    private var backup: some View {
        Section("Encrypted native recovery") {
            Text("Includes tasks, goals, memories, daily records, documents and recovery extras. Keep your native recovery key separately. Browser snapshots and backend sync are independent.")
            Button("Review revisions and slots") {
                preview = nil; cloud.automatic = false; cloud.checked = ""
                cloud.run { try await cloud.review() }
            }
            if cloud.slots != nil {
                Picker("Slot",selection:$cloud.slot) {
                    ForEach(1...3,id:\.self) { n in Text("Slot \(n)").tag(n) }
                }.onChange(of:cloud.slot) { _,number in
                    if let id = cloud.user { UserDefaults.standard.set(number,forKey:"cloud.slot." + id.uuidString) }
                    preview = nil; cloud.automatic = false; cloud.checked = ""; lastCheck = nil; verifyDaily = false
                }
                Text(cloud.current?.revision.uuidString ?? "Empty")
                Button("Upload encrypted snapshot") { action = "Upload all recovery records to slot \(cloud.slot), replacing any reviewed copy?" }
                if cloud.current != nil {
                    Button("Verify copy and preview restore") { cloud.run { try await verify() } }
                    if !cloud.checked.isEmpty { Text("Verified " + cloud.checked) }
                    if let preview {
                        Text("\(preview.vault.tasks.count) tasks, \(preview.vault.goals.count) goals, \(preview.vault.memories.count) memories and \(preview.entries.count) entries, plus recovery extras.")
                        RecoveryRehearsal(snapshot:preview,resume:false)
                        Button("Restore missing records") { action = "Restore this verified copy locally with routines paused?" }
                    }
                    Toggle("Verify daily while open",isOn:$verifyDaily)
                    if cloud.automatic { Button("Stop automatic uploads") { cloud.automatic = false } }
                    else { Button("Enable automatic uploads") { action = "Automatically replace this slot every five minutes while this screen is active? Includes all recovery records." } }
                    Button("Delete snapshot",role:.destructive) { action = "Delete the reviewed remote copy in slot \(cloud.slot)?" }
                }
            }
        }
    }
    private func verify() async throws -> String {
        preview = nil; cloud.checked = ""
        preview = try await cloud.read()
        lastCheck = .now; cloud.checked = Date.now.formatted()
        return "Verified with the native recovery key."
    }
    private var schedules: some View {
        Section("Cloud schedules") {
            Button("Refresh queue and inbox") { cloud.run { try await cloud.refresh() } }
            Picker("Report",selection:$kind) {
                ForEach(["briefing","review","reminder"],id:\.self) { Text($0) }
            }
            DatePicker("Run at",selection:$when,in:Date.now...)
            Picker("Repeat",selection:$minutes) {
                Text("Once").tag(0); Text("Daily").tag(1440); Text("Weekly").tag(10080)
            }
            Picker("Priority",selection:$priority) {
                Text("Low").tag(0); Text("Normal").tag(1); Text("High").tag(2)
            }
            Text("Only type, time, priority and recurrence go to the scheduler. Reports use local data when opened.")
            Button("Schedule") { selected = nil; action = "Schedule \(kind) at \(when.formatted())?" }
            ForEach(cloud.jobs) { job in
                VStack(alignment:.leading) {
                    Text(job.kind + " • " + job.status)
                    Text(job.run_at).font(.caption)
                    if job.status == "queued" {
                        Button("Apply time, priority and repeat") { selected = job; action = "Move \(job.kind) to \(when.formatted()) with the selected repeat and priority?" }
                        Button("Cancel schedule",role:.destructive) { selected = job; action = "Cancel \(job.kind) scheduled for \(job.run_at)?" }
                    }
                }.buttonStyle(.borderless)
            }
        }
    }
    private var inbox: some View {
        Section("Private inbox") {
            Toggle("Refresh every minute while open",isOn:$cloud.delivery)
            if let latest = cloud.inbox.first {
                Button("Read latest report aloud") {
                    let text = report(latest.kind)
                    cloud.run { try await voice.speak(text); return "Finished reading." }
                }
            }
            ForEach(cloud.inbox) { item in
                DisclosureGroup(item.kind + " • " + item.created_at) {
                    Text(report(item.kind))
                    if item.read_at == nil { Button("Mark read") { cloud.run { try await cloud.acknowledge(item) } } }
                }
            }
        }
    }
    private func perform(_ label:String) {
        switch label.split(separator:" ").first {
        case "Create": authenticate(true)
        case "Revoke": cloud.run { try await cloud.revokeOthers() }
        case "Upload": preview = nil; cloud.run { try await cloud.upload(db) }
        case "Automatically": preview = nil; cloud.automatic = true
        case "Delete": preview = nil; verifyDaily = false; cloud.run { try await cloud.remove() }
        case "Restore":
            if let preview {
                cloud.automatic = false
                cloud.run {
                    if db.hasChanges { try db.save() }
                    let added = try preview.restore(db.container,resume:false)
                    return preview.readBack(db.container,resume:false,added:added)
                }
            }
        case "Move","Cancel","Schedule":
            cloud.run { try await cloud.schedule(selected,kind:kind,time:when,minutes:minutes,priority:priority,remove:label.hasPrefix("Cancel")) }
        default: break
        }
    }
}

private struct PasswordRecovery: View {
    @ObservedObject var cloud: CloudAccount
    let email: String
    @Environment(\.scenePhase) private var phase
    @State private var code = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var expanded = false

    var body: some View {
        DisclosureGroup("Forgot cloud password?", isExpanded: $expanded) {
            Text("Enter your email above. This requires a recovery email with a numeric code. Resetting your cloud password cannot restore a lost vault key.")
                .font(.footnote)
            Button("Email recovery code") {
                clear()
                cloud.run { try await cloud.sendRecovery(email) }
            }.disabled(!email.contains("@"))
            SecureField("Recovery code",text:$code)
                .keyboardType(.numberPad).textContentType(.oneTimeCode)
            SecureField("New password (8+ characters)",text:$password).textContentType(.newPassword)
            SecureField("Confirm new password",text:$confirmation).textContentType(.newPassword)
            if !confirmation.isEmpty && confirmation != password {
                Text("Passwords do not match.").font(.caption)
            }
            Button("Reset cloud password") {
                let secret = password, otp = code
                clear()
                cloud.run { try await cloud.recoverPassword(email:email,code:otp,password:secret) }
            }.disabled(!email.contains("@") || !VaultSyncPolicy.validCode(code) ||
                       password.count < 8 || password != confirmation)
        }
        .onChange(of: phase) { _,phase in if phase == .background { clear() } }
        .onChange(of: expanded) { _,_ in clear() }
        .onChange(of: email) { _,_ in clear() }
        .onDisappear { clear() }
    }
    private func clear() {
        code = ""
        password = ""
        confirmation = ""
    }
}

private struct CloudCodeSignIn: View {
    @ObservedObject var cloud:CloudAccount
    let email:String
    @Binding var password:String
    @Environment(\.scenePhase) private var phase
    @State private var code = ""
    @State private var open = false

    var body:some View {
        DisclosureGroup("Sign in with an email code",isExpanded:$open) {
            Text("Existing accounts only. Requires numeric email sign-in codes on the Compass Supabase project. Enter your email above.").font(.footnote)
            Button("Request sign-in code") {
                password = ""
                code = ""
                cloud.run { try await cloud.sendSignInCode(email) }
            }.disabled(!email.contains("@"))
            SecureField("Email sign-in code",text:$code).keyboardType(.numberPad).textContentType(.oneTimeCode)
            Button("Verify and sign in") {
                let verification = code
                code = ""
                password = ""
                cloud.run { try await cloud.verifySignInCode(email,verification) }
            }.disabled(!email.contains("@") || !VaultSyncPolicy.validCode(code))
        }
        .onChange(of:email) { _,_ in code = "" }
        .onChange(of:open) { _,_ in code = "" }
        .onChange(of:phase) { _,state in if state == .background { code = "" } }
        .onDisappear { code = "" }
    }
}
