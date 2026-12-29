import SwiftUI
import SwiftData

private struct BankSnapshot: Decodable {
    struct Link: Decodable, Identifiable {
        let id: String
        let count: Int
    }
    struct Row: Decodable {
        let id, date, name: String
        let amount: Decimal
        let currency: String?
        let pending: Bool?
    }
    let items: [Link]
    let last: String?
    let mode: String
    let transactions: [Row]
}

struct BankDesk: View {
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.modelContext) private var db
    @Environment(\.openURL) private var open
    @Environment(\.scenePhase) private var phase
    @State private var snapshot: BankSnapshot?
    @State private var rows = [BankLine]()
    @State private var known = Set<String>()
    @State private var matches = Set<LedgerEntry>()
    @State private var selected = Set<String>()
    @State private var search = ""
    @State private var scope = "All"
    @State private var message = ""
    @State private var busy = false
    @State private var approveLink = false
    @State private var approveSync = false
    @State private var approveImport = false
    @State private var origin = ""
    @AppStorage("bank.cache.refresh.origin") private var refreshOrigin = ""
    private var autoRefresh:Bool { !refreshOrigin.isEmpty && refreshOrigin == backend.baseURL }
    @State private var generation = UUID()
    @State private var removing: BankSnapshot.Link?
    private var live: Bool { snapshot?.mode == "production" }
    private var chosen: [BankLine] { rows.filter { selected.contains($0.id) } }
    private var visible: [BankLine] {
        rows.filter { row in
            let matching = search.isEmpty || row.entry.description.localizedCaseInsensitiveContains(search) ||
                row.entry.day.formatted(date:.numeric,time:.omitted).contains(search)
            guard matching else { return false }
            switch scope {
            case "Ready": return allowed(row)
            case "Pending": return row.pending
            case "Matches": return known.contains(row.id) || matches.contains(row.entry)
            case "Selected": return selected.contains(row.id)
            default: return true
            }
        }
    }

    var body: some View {
        CompassList {
            if let snapshot {
                VStack(alignment:.leading,spacing:8) {
                    Label(live ? "Linked institutions" : "Test institutions",systemImage:"building.columns").font(.headline)
                    ForEach(snapshot.items) { link in
                        let total = snapshot.items.reduce(0.0) { $0 + Double($1.count) }
                        ProgressView(value:Double(link.count),total:max(1,total)) {
                            Text("…"+String(link.id.suffix(6)))
                        } currentValueLabel: { Text("\(link.count) records") }
                    }
                }.padding().compassCard().privacySensitive()
            }
            Section("Read-only Plaid access") {
                Text(backend.baseURL).font(.caption)
                Button("Check service and load cached transactions") { Task { await fetch(false) } }
                    .disabled(!backend.isConfigured)
                if let snapshot {
                    Text(live ? "Production • real accounts" : "Sandbox • test data only").bold()
                    Text("Last sync • " + (snapshot.last ?? "Never"))
                    Text("\(snapshot.items.count) links · \(snapshot.transactions.count) most recent records")
                    Text("Check your institution in Plaid. Chime availability depends on your provider. Never enter banking credentials in Compass.").font(.caption)
                    ForEach(snapshot.items) { link in
                        Button("Disconnect link …\(link.id.suffix(8)) • \(link.count) records",role:.destructive) { removing = link }
                    }
                    Button("Authorize a bank in Plaid") { approveLink = true }
                    Button("Sync linked accounts") { approveSync = true }
                    Toggle("Refresh cached records when this app becomes active",isOn:Binding(get:{ autoRefresh },set:{ refreshOrigin = $0 ? backend.baseURL : "" }))
                    Text("Refresh reads your backend cache when the app becomes active on this screen. It does not request a new bank sync.").font(.caption)
                }
                if busy { ProgressView() }
                if !message.isEmpty { Text(message) }
                NavigationLink("Use a CSV instead") { LedgerImport() }
            }
            if let snapshot {
                Section("Review USD transactions") {
                    Text("Showing \(rows.count) supported rows. \(snapshot.transactions.count - rows.count) unsupported or duplicate rows omitted. Pending charges and prior matches cannot be added. Exclude transfers and refunds yourself.").font(.caption).fridayLens()
                    Picker("Filter",selection:$scope) {
                        ForEach(["All","Ready","Pending","Matches","Selected"],id:\.self) { Text($0) }
                    }
                    if live {
                        Text("Select only verified income and spending. Saved entries are local copies and will not track later bank changes.").font(.caption)
                        Button("Review \(chosen.count) selected entries") { approveImport = true }.disabled(selected.isEmpty)
                        Button("Clear selection") { selected.removeAll() }.disabled(selected.isEmpty)
                    }
                    ForEach(visible) { row in
                        Button {
                            if !selected.insert(row.id).inserted { selected.remove(row.id) }
                        } label: { line(row) }.disabled(!live || !allowed(row))
                    }
                }
            }
        }.pageIdentity("BankDesk").navigationTitle("Bank reconciliation")
            .searchable(text:$search,prompt:"Merchant or date")
            .disabled(busy)
            .task { if autoRefresh && backend.isConfigured { await fetch(false) } }
            .onChange(of:backend.baseURL) { _,_ in refreshOrigin = ""; clear() }
            .onChange(of:phase) { _,new in
                if new == .active && autoRefresh && selected.isEmpty && !busy && (origin.isEmpty || origin == backend.baseURL) {
                    Task { await fetch(false) }
                }
            }
            .onDisappear { clear() }
            .alert("Disconnect this bank?",isPresented:Binding(get:{removing != nil},set:{if !$0 {removing=nil}}),presenting:removing) { link in
                Button("Revoke access",role:.destructive) { Task { await revoke(link) } }
                Button("Cancel",role:.cancel) {}
            } message: { link in
                Text("Revoke Plaid access for \(link.id) and delete its server snapshot of \(link.count) transactions. Entries imported into Daily log stay on this phone.")
            }
            .confirmationDialog("Open Plaid authorization through \(origin)? \(live ? "Live services may charge fees." : "Use test credentials only.")",isPresented:$approveLink,titleVisibility:.visible) {
                Button("Continue to authorization") { Task { await authorize() } }
            }
            .confirmationDialog("Ask the provider to sync transactions? Provider charges may apply. This clears the current selection.",isPresented:$approveSync,titleVisibility:.visible) {
                Button("Sync now") { Task { await fetch(true) } }
            }
            .confirmationDialog("Save \(chosen.count) entries to Daily log?",isPresented:$approveImport,titleVisibility:.visible) {
                Button("Save reviewed entries") { save() }
            } message: {
                Text("Net change " + usd(chosen.reduce(0) { $0 + $1.entry.cents }) + ". No money moves.")
            }
    }

    private func usd(_ cents:Int) -> String { (Decimal(cents)/100).formatted(.currency(code:"USD")) }

    private func line(_ row:BankLine) -> some View {
        HStack {
            if live && allowed(row) {
                Image(systemName:selected.contains(row.id) ? "checkmark.circle.fill" : "circle")
            }
            VStack(alignment:.leading) {
                Text(row.entry.description)
                Text(row.entry.day.formatted(date:.abbreviated,time:.omitted)).font(.caption).fridayLens()
                if row.pending { Text("Pending") }
                else if known.contains(row.id) { Text("Previously saved") }
                else if matches.contains(row.entry) { Text("Possible manual or CSV match") }
            }
            Spacer()
            Text(usd(row.entry.cents)).monospacedDigit()
        }
    }

    private func allowed(_ row: BankLine) -> Bool {
        !row.pending && !known.contains(row.id) && !matches.contains(row.entry)
    }
    private func revoke(_ link: BankSnapshot.Link) async {
        guard !busy, origin == backend.baseURL, let current = snapshot,
              current.items.contains(where: { $0.id == link.id && $0.count == link.count }) else { return }
        let id = generation
        busy = true
        do {
            try await backend.disconnectBank(link.id, mode: current.mode)
            guard generation == id else { return }
            clear()
            message = "Link removed. Reload cached transactions to see remaining accounts."
        } catch {
            guard generation == id else { return }
            clear()
            message = "Could not confirm removal. Reload before retrying. " + error.localizedDescription
        }
    }
    private func clear() {
        removing = nil
        generation = UUID()
        snapshot = nil
        origin = ""
        busy = false
        selected.removeAll()
        rows = []
        known.removeAll()
        matches.removeAll()
        message = ""
    }
    private func index(_ store:ModelContext) throws {
        let ledger = try store.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Expense" || $0.category == "Income" }))
        known = Set(ledger.compactMap(\.sourceID))
        matches = Set(ledger.map { LedgerEntry(day:Calendar.current.startOfDay(for:$0.created),description:$0.note,cents:$0.category == "Expense" ? -$0.amount : $0.amount) })
    }
    private func fetch(_ sync:Bool) async {
        guard !busy, backend.isConfigured, !sync || origin == backend.baseURL else { return }
        busy = true
        let id = generation
        let url = backend.baseURL
        defer { if id == generation { busy = false } }
        do {
            let status: CompassBackendStatus = try await backend.post("/status")
            guard generation == id, backend.baseURL == url else { return }
            guard status.bank == true else { clear(); message = "Bank service disabled. Manual and CSV entry are available."; return }
            let expected = snapshot?.mode
            let request: [String:Any] = sync ? ["expectedMode":expected ?? ""] : [:]
            let state: BankSnapshot = try await backend.post(sync ? "/bank/sync" : "/bank/records",body:request)
            guard generation == id, backend.baseURL == url else { return }
            guard ["production","sandbox"].contains(state.mode) else { throw URLError(.cannotParseResponse) }
            try index(db)
            let parser = BankLine.parser()
            var seen = Set<String>()
            rows = state.transactions.prefix(500).compactMap { item in
                guard let line = BankLine(origin:url,remoteID:item.id,date:item.date,name:item.name,amount:item.amount,currency:item.currency,pending:item.pending,parser:parser),
                      seen.insert(line.id).inserted else { return nil }
                return line
            }
            selected.removeAll()
            snapshot = state
            origin = url
            message = sync ? "Provider sync completed." : "Loaded backend records."
        } catch { if id == generation { clear(); message = error.localizedDescription } }
    }

    private func authorize() async {
        struct Ticket: Decodable { let linkToken, ticket:String }
        guard !busy, origin == backend.baseURL, let mode = snapshot?.mode else { return }
        let id = generation
        busy = true
        defer { if id == generation { busy = false } }
        do {
            let ticket: Ticket = try await backend.post("/bank/link",body:["expectedMode":mode])
            guard id == generation, origin == backend.baseURL, phase == .active else { return }
            guard ticket.ticket.range(of:#"^[a-f0-9]{64}$"#,options:.regularExpression) != nil,
                  ticket.linkToken.hasPrefix("link-" + mode + "-"),
                  ticket.linkToken.range(of:#"^[a-zA-Z0-9_-]{8,512}$"#,options:.regularExpression) != nil,
                  let url = URL(string:origin + "/bank-connect#" + ticket.ticket + "&" + ticket.linkToken) else {
                throw URLError(.cannotParseResponse)
            }
            message = "Return here after authorization and choose Sync linked accounts."
            open(url) { ok in if !ok { message = "Could not open authorization." } }
        } catch { if id == generation { message = error.localizedDescription } }
    }
    private func save() {
        guard !busy, live, origin == backend.baseURL, !chosen.isEmpty else { return }
        do {
            let store = ModelContext(db.container)
            store.autosaveEnabled = false
            try index(store)
            var unique = Set<LedgerEntry>()
            let batch = chosen
            guard batch.allSatisfy({ allowed($0) && unique.insert($0.entry).inserted }) else {
                selected.removeAll()
                message = "Matching entries detected. Review again and select only one of any identical pair."
                return
            }
            for line in batch {
                let item = DailyRecord(line.label,line.entry.description,abs(line.entry.cents))
                item.created = line.entry.day
                item.sourceID = line.id
                store.insert(item)
            }
            try store.save()
            known.formUnion(batch.map(\.id))
            matches.formUnion(unique)
            selected.removeAll()
            message = "Saved \(batch.count) local copies."
        } catch { message = error.localizedDescription }
    }
}
