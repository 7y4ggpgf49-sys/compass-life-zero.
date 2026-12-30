import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import EventKit

struct LifeProjectsDesk: View {
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Life projects" }) private var records:[DailyRecord]
    @State private var search = ""
    var body: some View {
        let entries = records.compactMap { LifeEntry.decode($0) }.sorted { $0.scheduled < $1.scheduled }
        CompassList {
            Section("Workspaces") {
                ForEach(LifeArea.allCases) { area in
                    let count = entries.filter { area.kinds.contains($0.kind) }.count
                    NavigationLink {
                        LifeWorkspace(area:area)
                    } label: {
                        Label(area.rawValue,systemImage:area.icon).badge(count)
                    }
                }
            }
            LifeWatchPanel()
            Section(search.isEmpty ? "Coming up" : "Matching records") {
                ForEach(entries.filter { item in
                    search.isEmpty ? item.scheduled >= .now && !["Closed","Done","Archive","Settled"].contains(item.state) : item.summary.localizedCaseInsensitiveContains(search)
                }.prefix(search.isEmpty ? 8 : 100)) { item in
                    if let area = LifeArea.allCases.first(where:{ $0.kinds.contains(item.kind) }) {
                        NavigationLink { LifeEdit(area:area,entry:item) } label: { LifeRow(item:item) }
                    }
                }
            }
        }
        .pageIdentity("LifeProjectsDesk").navigationTitle("Life projects")
        .searchable(text:$search,prompt:"Find plans and notes")
    }
}

extension LifeEntry {
    static func decode(_ row:DailyRecord) -> LifeEntry? {
        guard let key = row.sourceID, key.hasPrefix("life1:"),
              let item = try? JSONDecoder().decode(Self.self,from:Data(row.note.utf8)),
              key == "life1:" + item.id.uuidString else { return nil }
        return item
    }
}

private struct LifeRow: View {
    let item:LifeEntry
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            Text(verbatim:item.title).font(.headline).fridayLens()
            Text(verbatim:[item.group,item.kind.form.label,item.state].filter{ !$0.isEmpty }.joined(separator:" • ")).font(.caption)
            Text(item.scheduled.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary)
            if let amount = item.measure { Text(verbatim:amount).font(.subheadline).monospacedDigit() }
        }.padding(.vertical,4)
    }
}

private struct LifeWorkspace: View {
    let area:LifeArea
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Life projects" }) private var records:[DailyRecord]
    @State private var group = ""
    @State private var filter = ""
    @State private var search = ""
    @State private var newKind: LifeKind?
    var body: some View {
        let entries = records.compactMap { LifeEntry.decode($0) }.filter { area.kinds.contains($0.kind) }.sorted { $0.scheduled < $1.scheduled }
        let groups = Set(entries.map(\.group).filter { !$0.isEmpty }).sorted()
        let subset = entries.filter { group.isEmpty || $0.group == group }
        let shown = subset.filter { (filter.isEmpty || $0.kind.id == filter) && (search.isEmpty || $0.summary.localizedCaseInsensitiveContains(search)) }
        CompassList {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(area.kinds) { kind in
                        let count = subset.filter { $0.kind == kind }.count
                        Button {
                            filter = filter == kind.id ? "" : kind.id
                        } label: {
                            VStack(alignment:.leading) {
                                Label(String(count),systemImage:area.icon).font(.title3.bold())
                                Text(kind.form.label).font(.caption)
                            }.padding(12).compassCard()
                        }.buttonStyle(.plain).accessibilityAddTraits(filter == kind.id ? .isSelected : [])
                    }
                }
            }
            Section {
                Menu {
                    ForEach(area.kinds) { kind in Button(kind.form.label) { newKind = kind } }
                } label: { Label("New record",systemImage:"plus.circle.fill").font(.headline) }
                Picker(area.grouping,selection:$group) {
                    Text("All").tag("")
                    ForEach(groups,id:\.self) { Text(verbatim:$0).tag($0) }
                }
                Picker("Show",selection:$filter) {
                    Text("All types").tag("")
                    ForEach(area.kinds) { Text($0.form.label).tag($0.id) }
                }
            }
            if !subset.isEmpty {
                if !group.isEmpty || groups.isEmpty {
                    LifeComparison(area:area,items:subset)
                } else {
                    Text("Choose a \(area.grouping.lowercased()) to compare records and see totals.").font(.caption)
                }
            }
            Section("Tools") {
                switch area {
                case .people:
                    NavigationLink("Recurring check-ins") { AlertSeries() }
                case .work:
                    NavigationLink("Projects & milestones") { ProjectDesk() }
                    NavigationLink("Resume formatting") { OfficeDesk() }
                case .travel:
                    NavigationLink("Packing checklist") { PackingTool() }
                    NavigationLink("Flight times") { FlightClock() }
                    NavigationLink("Monitor public travel conditions") { ResearchMonitor() }
                case .photo:
                    NavigationLink("Shot lists & estimates") { ProjectDesk() }
                    NavigationLink("Design a graphic") { CreativeTools() }
                case .files:
                    NavigationLink("Document library") { DocumentIndex() }
                    NavigationLink("Edit a PDF") { PDFMarkupDesk() }
                case .sources:
                    NavigationLink("Evidence notebook") { EvidenceDesk() }
                    NavigationLink("Monitor source changes") { ResearchMonitor() }
                case .home:
                    NavigationLink("Build checklist") { ProjectDesk() }
                }
                NavigationLink("Search public sources & weather") { ResearchDesk() }
            }
            Section("Records • \(shown.count)") {
                ForEach(shown) { item in
                    NavigationLink { LifeEdit(area:area,entry:item) } label: { LifeRow(item:item) }
                }
                if !shown.isEmpty {
                    ShareLink("Share listed records as text",item:shown.map(\.summary).joined(separator:"\n\n"))
                }
            }
        }
        .pageIdentity("LifeWorkspace").navigationTitle(area.rawValue)
        .searchable(text:$search,prompt:"Search titles, tags and notes")
        .onChange(of:groups) { _,values in if !values.contains(group) { group = "" } }
        .orbitSheet(item:$newKind) { kind in
            NavigationStack { LifeEdit(area:area,entry:LifeEntry(kind,group:group),creating:true) }
        }
    }
}

private struct LifeComparison: View {
    let area:LifeArea
    let items:[LifeEntry]
    func entries(_ kinds:LifeKind...) -> [LifeEntry] { items.filter { kinds.contains($0.kind) } }
    func total(_ values:[LifeEntry]) -> Double { values.reduce(0) { $0 + $1.cost } }
    func money(_ value:Double) -> String { LifeEntry.cash(value) }
    @ViewBuilder func compare(_ kind:LifeKind,_ heading:String,descending:Bool = false) -> some View {
        let candidates = entries(kind)
        if !candidates.isEmpty {
            Section(heading) {
                ForEach(candidates.sorted { descending ? $0.cost > $1.cost : $0.cost < $1.cost }) { item in
                    VStack(alignment:.leading) {
                        Text(verbatim:item.title).bold()
                        Text(verbatim:item.measure ?? "")
                        if kind == .ride { Text("\(LifeEntry.decimal(item.n("Minutes"))) minutes") }
                        if kind == .price { Text(verbatim:item["Specifications"] + " " + item["Trade-offs"]) }
                    }
                }
            }
        }
    }
    var body: some View {
        switch area {
        case .people:
            let budget = entries(.activity).reduce(0) { $0 + $1.n("Group budget") }
            let paid = total(entries(.shared))
            Section("Group costs") {
                LabeledContent("Budget",value:money(budget))
                LabeledContent("Spent",value:money(paid))
                LabeledContent("Remaining",value:money(budget-paid))
                let byPayer = Dictionary(grouping:entries(.shared),by: { $0["Paid by"] })
                ForEach(byPayer.keys.sorted(),id:\.self) { payer in
                    LabeledContent(payer.isEmpty ? "Unassigned" : payer,value:money(total(byPayer[payer] ?? [])))
                }
            }
        case .work: compare(.job,"Annual compensation • highest first",descending:true)
        case .sources:
            compare(.price,"Delivered cost • lowest first")
            Section("Source comparison • your assessments") {
                ForEach(entries(.article)) { e in
                    VStack(alignment:.leading,spacing:4) {
                        Text(verbatim:e.title + " • " + e.state).bold()
                        Text(verbatim:e["Claim"])
                        Text(verbatim:e["Supporting passage"])
                        Text(verbatim:e["Caveats"]).font(.caption)
                        if let url = e.sourceURL { Link("Open original",destination:url) }
                    }
                }
            }
        case .travel:
            let plans = entries(.trip)
            let budget = plans.reduce(0) { $0 + $1.n("Group budget") }
            let committed = entries(.stop,.ride,.stay).filter { ["Scheduled","Booked","Done"].contains($0.state) }
            let projected = total(plans)+total(committed)
            let actual = total(entries(.expense))
            Section("Trip budget") {
                LabeledContent("Budget",value:money(budget))
                LabeledContent("Daily allowance + bookings",value:money(projected))
                LabeledContent("Expenses recorded",value:money(actual))
                LabeledContent("Unspent",value:money(budget-actual))
                if plans.count == 1 { LabeledContent("Planned per traveler",value:money(projected/max(1,plans[0].n("People",1)))) }
                if !committed.isEmpty {
                    ShareLink("Share chronological itinerary",item:committed.map { $0.date.formatted()+" • "+$0.title+"\n"+[$0["Address"],$0["Place"],$0["From"],$0["To"]].filter{ !$0.isEmpty }.joined(separator:" • ") }.joined(separator:"\n\n"))
                }
            }
            compare(.stay,"Stay totals")
            compare(.ride,"Route costs")
        case .photo:
            Section("Business overview") {
                LabeledContent("Client balances",value:money(total(entries(.client))))
                LabeledContent("Equipment replacement",value:money(total(entries(.gear))))
                LabeledContent("Assets awaiting delivery",value:String(entries(.asset).filter { $0.state != "Delivered" }.count))
            }
        case .home:
            compare(.rent,"Monthly cost • lowest first")
            let supplies = total(entries(.material))
            let labor = entries(.build).reduce(0) { $0 + $1.n("Labor") }
            let budget = entries(.build).reduce(0) { $0 + $1.n("Project budget") }
            let reserve = entries(.build).map { $0.n("Contingency percent") }.max() ?? 0
            let estimate = (supplies+labor)*(1+reserve/100)
            Section("Construction") {
                LabeledContent("Materials including waste",value:money(supplies))
                LabeledContent("Labor",value:money(labor))
                LabeledContent("With highest phase contingency",value:money(estimate))
                LabeledContent("Remaining across phase budgets",value:money(budget-estimate))
                let list = entries(.material).filter { $0.state == "Needed" }.map { $0.title+" • "+$0["Quantity"]+" "+$0["Unit"]+" • "+$0["Supplier"] }
                if !list.isEmpty { ShareLink("Share shopping list",item:list.joined(separator:"\n")) }
            }
            Section("Vehicle") {
                let reading = entries(.drive).map { $0.n("End odometer") }.max() ?? 0
                LabeledContent("Miles logged",value:LifeEntry.decimal(total(entries(.drive))))
                LabeledContent("Service costs",value:money(total(entries(.oil,.service).filter { $0.state == "Completed" })))
                LabeledContent("Fuel",value:money(entries(.drive).reduce(0) { $0 + $1.n("Fuel cost") }))
                ForEach(entries(.oil,.service).filter { $0.n("Interval miles") > 0 && $0.n("Service odometer")+$0.n("Interval miles") <= reading }) { e in
                    Label("Mileage reached • "+e.title,systemImage:"wrench")
                }
            }
        case .files: EmptyView()
        }
    }
}

private struct LifeEdit: View {
    let area:LifeArea
    @State var entry:LifeEntry
    @State private var baseline:LifeEntry?
    var creating = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var removing = false
    @State private var importing = false
    @State private var pending:LifeFile?
    @State private var working = false
    @State private var status = ""
    @State private var draft = ""
    @State private var exporting = false
    @State private var pdf:StudioDocument?
    @State private var calendar = EKEventStore()
    @State private var selection: CalendarEditor.Selection?
    @FocusState private var numericField:String?
    @FocusState private var detailField:String?
    @AppStorage("life.showIncomplete") private var incomplete = false
    @State private var editingFields = Set<String>()
    private var missing:[String] { spec.details.filter { entry[$0].trimmingCharacters(in:.whitespacesAndNewlines).isEmpty } }
    private var highlights:some View {
        VStack(alignment:.leading,spacing:10) {
            Label(spec.label,systemImage:area.icon).font(.title2.bold()).fridayLens()
            switch area {
            case .people:
                Label(entry.scheduled.formatted(date:.long,time:.omitted),systemImage:"person.crop.circle")
            case .travel:
                Label(entry.scheduled.formatted(),systemImage:"mappin.and.ellipse").fridayLens(.deadline)
            case .work:
                Label(spec.date + " · " + entry.date.formatted(),systemImage:"calendar.badge.clock")
            case .sources:
                if let url = entry.sourceURL { Link(url.host ?? url.absoluteString,destination:url) }
                else { Label("No source linked",systemImage:"link.badge.plus") }
            case .files:
                Label(entry.group.isEmpty ? "Unfiled" : entry.group,systemImage:"folder")
            case .photo,.home:
                if let measure = entry.measure { Text(measure).font(.title3.monospacedDigit()) }
                else { Text(spec.date + " · " + entry.date.formatted()) }
            }
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(spec.states,id:\.self) { state in
                        Button {
                            entry.state = state
                        } label: {
                            Label(state,systemImage:entry.state == state ? "checkmark.circle.fill" : "circle")
                        }.buttonStyle(.bordered).accessibilityAddTraits(entry.state == state ? .isSelected : [])
                    }
                }
            }
            if !spec.details.isEmpty {
                ProgressView(value:Double(spec.details.count-missing.count),total:Double(spec.details.count)) {
                    Text("\(spec.details.count-missing.count) of \(spec.details.count) details filled").font(.caption)
                }
            }
        }.padding().compassCard(20,refract:true)
    }
    private var spec:LifeKind.Form { entry.kind.form }
    private func field(_ key:String) -> Binding<String> {
        Binding(get:{ entry[key] },set:{ entry[key] = $0 })
    }
    var body: some View {
        CompassForm {
            LifeProjectFill(entry:$entry,extracted:pending?.extracted ?? "")
            highlights.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            Section {
                TextField(entry.kind == .person ? "Name" : "Title",text:$entry.title)
                TextField(area.grouping,text:$entry.group)

                DatePicker(spec.date,selection:$entry.date,displayedComponents:entry.kind == .person ? [.date] : [.date,.hourAndMinute])
                if entry.kind == .person { Text("Next birthday • " + entry.scheduled.formatted()) }
            }
            Section("Details") {
                Toggle("Focus on unfinished details",isOn:$incomplete)
                    .onChange(of:incomplete,initial:true) { _,active in editingFields = active ? Set(missing) : [] }
                ForEach(spec.details.filter { !incomplete || editingFields.contains($0) || missing.contains($0) },id:\.self) { key in
                    VStack(alignment:.leading) {
                        Text(key).font(.caption).foregroundStyle(.secondary)
                        TextField(key,text:field(key),axis:.vertical).lineLimit(1...8).focused($detailField,equals:key).guideField(key,empty:entry[key].isEmpty)
                    }
                }
                if entry.kind == .job || entry.kind == .training { Text("Separate skills or topics with commas or new lines.").font(.caption) }
                TextField("Source • https://",text:$entry.link).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                if let url = entry.sourceURL { SourceCitation(source:CompassSource(title:entry.title,url:url)) }
            }
            if !spec.numbers.isEmpty {
                Section("Estimates • \(Locale.current.currency?.identifier ?? "USD")") {
                    ForEach(spec.numbers,id:\.self) { key in
                        LabeledContent(key) {
                            TextField("0",text:field(key)).focused($numericField,equals:key).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                        }
                    }
                    Text("Blank quantities default to one. Other blank amounts count as zero.").font(.caption)
                    if let measure = entry.measure { Text(verbatim:measure).monospacedDigit().font(.headline) }
                }
            }
            if entry.kind.locationSearch { LifePlaceSearch(entry:$entry) }
            notes
            LifeAssist(entry:$entry,draft:$draft)
            actions
            if !status.isEmpty { Section { Text(verbatim:status) } }
            if !creating { Button("Delete record",role:.destructive) { removing = true } }
        }
        .onAppear { if baseline == nil { baseline = entry } }
        .pageIdentity("LifeEdit").navigationTitle(spec.label)
        .navigationBarTitleDisplayMode(.inline)
        .disabled(working)
        .interactiveDismissDisabled(creating && (!entry.title.isEmpty || pending != nil))
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement:.keyboard) {
                if numericField != nil {
                    Spacer()
                    Button("Done") { numericField = nil }
                }
            }
            if creating { ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } } }
            ToolbarItem(placement:.confirmationAction) { Button("Save") { save() }.disabled(working) }
        }
        .confirmationDialog("Delete this record and its local file?",isPresented:$removing,titleVisibility:.visible) {
            Button("Delete",role:.destructive) { save(delete:true) }
        }
        .orbitSheet(item:$selection) { item in CalendarEditor(selection:item,store:calendar) { selection = nil } }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.pdf,.html,.plainText,.image,OfficeFile.docx,.commaSeparatedText]) { result in
            guard case .success(let url) = result else { return }
            working = true
            Task {
                defer { working = false }
                do {
                    let file = try await Task.detached { try LifeFile.load(url) }.value
                    pending = file
                    entry.attachment = nil
                    if entry.title.isEmpty { entry.title = file.name }
                    if entry.notes.isEmpty { entry.notes = file.extracted }
                    status = "Save the record to keep a local copy."
                } catch { status = "Couldn’t read this file. Use a supported file up to 10 MB, or paste text." }
            }
        }
        .fileExporter(isPresented:$exporting,document:pdf,contentType:.pdf,defaultFilename:"Compass draft") { result in
            do { _ = try result.get(); status = "PDF saved." } catch { status = error.localizedDescription }
        }
    }

    @ViewBuilder private var notes: some View {
        Section("Notes & source material") {
            TextField("Notes or pasted text",text:$entry.notes,axis:.vertical).lineLimit(3...12)
            if entry.kind.acceptsFile {
                if let name = entry.attachment, let url = LifeFile.location(entry.id,name) {
                    Text(verbatim:name)
                    if FileManager.default.fileExists(atPath:url.path) {
                        ShareLink("Share file copy",item:url)
                    } else {
                        Text("The file copy is unavailable on this device.")
                        Button("Choose replacement") { importing = true }
                    }
                } else {
                    Button(pending?.name ?? "Import a file copy") { importing = true }
                    Text("Only the record is in Compass recovery. Keep the original file separately. One local file up to 10 MB. Empty notes receive an excerpt of readable text, up to 95 KB or the first 100 PDF pages.").font(.caption)
                    if let file = pending, !file.extracted.isEmpty, !entry.notes.contains(file.extracted) {
                        Button("Append extracted text") { entry.notes += "\n" + file.extracted }
                    }
                }
                if !entry.notes.isEmpty {
                    Button("Extract text from pasted HTML") { draft = LifeBrief.readable(entry.notes) }
                    Button("Summarize notes locally") { draft = LifeBrief.digest(entry.notes) }
                    Text("Summaries select up to four original sentences. Check the source before relying on them.").font(.caption)
                }
            }
        }
    }

    @ViewBuilder private var actions: some View {
        let tips = LifeBrief.suggestions(entry)
        if !tips.isEmpty {
            Section("Suggestions to review") {
                ForEach(tips.indices,id:\.self) { i in Text(verbatim:tips[i]).textSelection(.enabled) }
                Button("Use suggestions as draft") { draft = tips.joined(separator:"\n\n") }
            }
        }
        Section("Next actions") {
            if entry.kind == .job {
                Button("Extract requirements from posting") {
                    let source = LifeBrief.readable(entry["Posting"] + "\n" + entry.notes)
                    let cues = ["required","must","experience","qualified","proficient","degree","certification","skills","preferred","years"]
                    let lines = source.components(separatedBy:CharacterSet(charactersIn:"\n.")).filter { line in
                        cues.contains(where:{ line.localizedCaseInsensitiveContains($0) })
                    }.prefix(12)
                    draft = lines.joined(separator:"\n")
                    status = draft.isEmpty ? "Paste the job description in Posting or Notes. No matching requirements found." : "Review the extracted lines and enter the relevant skills above."
                }
            }
            Button("Add to Apple Calendar") { schedule() }
            if ![LifeKind.article,.document].contains(entry.kind) {
                Button(entry.kind == .job ? "Draft cover letter" : entry.kind == .resume ? "Build resume" : "Prepare draft") { draft = LifeBrief.draft(entry) }
            }
            if let query = lookup, let url = searchURL(query) {
                Link("Search web for "+query,destination:url)
                Text("Opens a public search with the words shown. Exclude private information.").font(.caption)
            }
            ShareLink("Share record",item:entry.summary)
        }
        if !draft.isEmpty {
            Section("Editable draft") {
                TextField("Draft",text:$draft,axis:.vertical).lineLimit(4...16)
                Button("Save draft in Studio") {
                    let store = ModelContext(context.container)
                    store.insert(DailyRecord("Draft",draft,0))
                    do { try store.save(); status = "Saved in Studio." } catch { status = error.localizedDescription }
                }
                Button("Export draft PDF") {
                    do { pdf = try StudioDocument(text:draft,pdf:true); exporting = true }
                    catch { status = error.localizedDescription }
                }
                ShareLink("Share draft",item:draft)
            }
        }
    }

    private var lookup:String? {
        guard !entry.title.isEmpty else { return nil }
        switch entry.kind {
        case .job: return entry.title+" jobs "+entry["Company"]
        case .training: return entry.title+" certification requirements "+entry["Provider"]
        case .price: return entry.title+" price reviews"
        case .rent: return entry.title+" rentals"
        case .oil,.service: return entry["Vehicle"]+" "+entry["Symptoms"]+" service bulletin recalls"
        case .material: return entry.title+" building supplies"
        default: return nil
        }
    }
    private func searchURL(_ text:String) -> URL? {
        var url = URLComponents(string:"https://duckduckgo.com/")
        url?.queryItems = [URLQueryItem(name:"q",value:text)]
        return url?.url
    }

    private func schedule() {
        let event = EKEvent(eventStore:calendar)
        event.title = spec.label + " • " + entry.title
        event.startDate = entry.scheduled
        event.endDate = event.startDate.addingTimeInterval(max(1,min(1440,entry.n("Duration minutes",30)))*60)
        event.location = entry["Address"]
        if entry.kind == .person { event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith:.yearly,interval:1,end:nil)) }
        event.addAlarm(EKAlarm(relativeOffset:-3600))
        selection = CalendarEditor.Selection(event:event)
    }

    private func save(delete:Bool = false) {
        entry.group = entry.group.trimmingCharacters(in:.whitespacesAndNewlines)
        if !delete, let validation = entry.validation { status = validation; return }
        let db = ModelContext(context.container)
        db.autosaveEnabled = false
        let key = "life1:" + entry.id.uuidString
        let filter = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Life projects" && $0.sourceID == key })
        var copied:URL?
        var committed = false
        do {
            let matches = try db.fetch(filter)
            let record:DailyRecord
            if creating {
                guard matches.isEmpty,!delete else { throw LifeIssue.stale }
                record = DailyRecord("Life projects","",0)
                db.insert(record)
            } else {
                guard let baseline,matches.count == 1,let current = matches.first,
                      LifeEntry.decode(current) == baseline else {
                    status = "The stored record changed or is unavailable. Your draft is still here. Reopen the latest record before saving."
                    return
                }
                record = current
            }
            if delete { db.delete(record) }
            else {
                if let pending {
                    try pending.store(entry.id)
                    copied = LifeFile.location(entry.id,pending.name)
                    entry.attachment = pending.name
                }
                record.note = String(decoding:try JSONEncoder().encode(entry),as:UTF8.self)
                record.sourceID = key
            }
            try db.save()
            committed = true
            let reader = ModelContext(context.container)
            let saved = try reader.fetch(filter)
            if delete {
                guard saved.isEmpty else { throw LifeIssue.stale }
                if let name = baseline?.attachment,let url = LifeFile.location(entry.id,name),
                   FileManager.default.fileExists(atPath:url.path) {
                    try FileManager.default.removeItem(at:url)
                }
            } else {
                guard saved.count == 1,let current = saved.first,LifeEntry.decode(current) == entry else { throw LifeIssue.stale }
            }
            dismiss()
        } catch {
            if committed {
                status = "The database accepted the change but verification or file cleanup failed. Check the record and local file before retrying."
            } else {
                if let copied {
                    do { try FileManager.default.removeItem(at:copied) }
                    catch { status = "The record was not saved. A local file copy may remain."; return }
                    entry.attachment = baseline?.attachment
                }
                status = error.localizedDescription
            }
        }
    }
}
