import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct VitalLedger: View {
    @Environment(\.modelContext) private var db
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Expense" || $0.category == "Income" },sort:\DailyRecord.created) private var rows:[DailyRecord]
    @State private var days = 30
    @State private var file:OfficeFile?
    @State private var exporting = false
    @State private var picking = false
    @State private var pending:[LedgerEntry] = []
    @State private var status = ""
    private var selected:[DailyRecord] { rows.filter { $0.created >= Vital.start(days) && $0.created <= Date() } }
    var body:some View {
        CompassList("VitalLedger",["Connect Chime", "Excel ledger"]) {
            HStack {
                ForEach(["Income","Expense"],id:\.self) { kind in
                    let records = selected.filter { $0.category == kind }
                    VStack(alignment:.leading) {
                        Text(kind).font(.caption)
                        let cents = records.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
                        Text((cents/100).formatted(.currency(code:"USD"))).font(.headline).monospacedDigit()
                        Text("\(records.count) entries").font(.caption)
                    }.padding().frame(maxWidth:.infinity).compassCard()
                }
            }
            Section("Connect Chime") {
                Text("Use production Plaid Link, search for Chime and authorize in the provider’s flow. If the institution or account is unavailable, use a statement CSV with signed dollar amounts.").font(.footnote)
                NavigationLink("Open secure bank linking") { BankDesk() }
                NavigationLink("Import statement CSV") { LedgerImport() }
            }.id("Connect Chime")
            Section("Excel ledger") {
                Picker("Recorded days",selection:$days) { ForEach([7,30,90,365],id:\.self) { Text(String($0)).tag($0) } }
                Text("Export includes transaction dates, descriptions and amounts in an unencrypted file. Use one worksheet with up to 999 entries and keep dates as YYYY-MM-DD text. Negative USD amounts are expenses.")
                Button("Export \(selected.count) entries to XLSX") { write() }.disabled(!(1...999).contains(selected.count))
                Button("Preview XLSX import") { picking = true }
                if !status.isEmpty { Text(status) }
            }.id("Excel ledger")
            if !pending.isEmpty {
                Section("Check amounts and signs") {
                    Button("Import \(pending.count) new entries") {
                        let fresh = unique(pending)
                        guard fresh == pending else { pending = fresh; status = "Ledger changed. Review again."; return }
                        let records = fresh.map { item in
                            let row = DailyRecord(item.cents < 0 ? "Expense" : "Income",item.description,abs(item.cents))
                            row.created = item.day
                            return row
                        }
                        if Vital.save(db,records,status:&status) { pending = [] }
                    }
                    Button("Discard preview",role:.cancel) { pending = [] }
                    ForEach(pending,id:\.self) { item in
                        LabeledContent(item.day.formatted(date:.abbreviated,time:.omitted) + " · " + item.description,value:Vital.usd(item.cents))
                    }
                }
            }
        }.pageIdentity("VitalLedger").navigationTitle("Banks and files")
        .fileExporter(isPresented:$exporting,document:file,contentType:OfficeFile.xlsx,defaultFilename:"Compass ledger") { result in
            if case .failure(let error) = result { status = error.localizedDescription }
        }
        .fileImporter(isPresented:$picking,allowedContentTypes:[OfficeFile.xlsx]) { result in
            pending = []
            Task {
                do {
                    let url = try result.get()
                    let values = try await Task.detached {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let handle = try FileHandle(forReadingFrom:url)
                        defer { try? handle.close() }
                        guard let bytes = try handle.read(upToCount:5_000_001), bytes.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
                        let reader = OfficeReader()
                        try reader.read(bytes,word:false)
                        guard reader.sheets.count == 1, let sheet = reader.sheets.first,
                              !sheet.cells.indices.contains(where:{ !sheet.literal.contains($0) && sheet.cells[$0].hasPrefix("=") }) else {
                            throw OfficeIssue.incompatible
                        }
                        return try LedgerEntry.parse(sheet.csv())
                    }.value
                    pending = unique(values)
                    status = "Skipped \(values.count - pending.count) identical dates, descriptions and amounts."
                } catch { status = error.localizedDescription }
            }
        }
    }
    private func unique(_ values:[LedgerEntry]) -> [LedgerEntry] {
        var known = Set(rows.map { LedgerEntry(day:Calendar.current.startOfDay(for:$0.created),description:Vital.clean($0.note),cents:$0.category == "Income" ? $0.amount : -$0.amount) })
        return values.filter { known.insert($0).inserted }
    }
    private func write() {
        var sheet = OfficeSheet()
        sheet.cells[0] = "Date"; sheet.cells[1] = "Description"; sheet.cells[2] = "Amount"
        sheet.bold = [0,1,2]
        let date = DateFormatter()
        date.locale = Locale(identifier:"en_US_POSIX")
        date.calendar = Calendar(identifier:.gregorian)
        date.dateFormat = "yyyy-MM-dd"
        for (i,row) in selected.enumerated() {
            let start = (i+1)*8
            sheet.cells[start] = date.string(from:row.created)
            sheet.cells[start+1] = row.note.isEmpty ? row.category : row.note
            sheet.literal.formUnion([start,start+1])
            sheet.cells[start+2] = NSDecimalNumber(decimal:Decimal(row.category == "Expense" ? -row.amount : row.amount)/100).stringValue
            sheet.formats[start+2] = .dollars
        }
        do {
            file = OfficeFile(try OfficeXML.export(text:"",sheet:sheet,word:false))
            exporting = true
        } catch { status = error.localizedDescription }
    }
}
