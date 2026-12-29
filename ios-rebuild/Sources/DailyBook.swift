import SwiftUI
import SwiftData
import Charts
import PDFKit
import UniformTypeIdentifiers
import Vision
import UIKit

@Model final class DailyRecord {
    var draftSyncID: UUID?
    var logSyncID: UUID?
    var documentTags: [String]?
    var sourceID: String?
    var created: Date
    var category: String
    var note: String
    var amount: Int
    init(_ category: String, _ note: String, _ amount: Int) {
        created = Date()
        self.category = category
        self.note = note
        self.amount = amount
    }
}

struct DailyBook: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \DailyRecord.created, order: .reverse) private var rows: [DailyRecord]
    @State private var kind = "Expense"
    @State private var value = ""
    @State private var note = ""
    @State private var error = ""
    @State private var search = ""
    private let kinds = ["Expense","Income","Water (oz)","Protein (g)","Sleep (min)","Training (min)","Mood (1–10)","Journal","Draft","Smoking (sessions)","Caffeine (servings)","Alcohol (servings)","Supplements (servings)","Work (min)","Learning (min)","Calories","Faith","Relationships","Grooming","Projects","Knowledge","Decisions","Emergency plan","Health notes","Housing","Vehicle","Travel","Inventory"]
    static let notes = ["Journal","Draft","Faith","Relationships","Grooming","Projects","Knowledge","Decisions","Emergency plan","Health notes","Housing"]
    private var money: Bool { ["Expense","Income","Vehicle","Travel","Inventory"].contains(kind) }
    @State private var entryDate = Date()
    let initialCategory:String
    init(category: String = "Expense") { initialCategory = category; _kind = State(initialValue: category) }
    private var written: Bool { Self.notes.contains(kind) }
    private var week: [DailyRecord] {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: Date())) ?? Date()
        return rows.filter { $0.created >= start && $0.created <= Date() }
    }
    private func total(_ category: String) -> Int {
        week.filter { $0.category == category }.reduce(0) { $0 + $1.amount }
    }
    private func dollars(_ cents: Int) -> String {
        (Double(cents)/100).formatted(.currency(code: "USD"))
    }
    var body: some View {
        CompassForm("DailyBook",["Last seven days • manual entries", "New entry • stored on this device", "History"]) {
            NavigationLink("Monthly budget and spending") { MonthlyBudget() }
            NavigationLink("Reconcile transactions from CSV") { LedgerImport() }
            Section("Last seven days • manual entries") {
                LabeledContent("Cash flow", value: dollars(total("Income") - total("Expense")))
                LabeledContent("Spending", value: dollars(total("Expense")))
                LabeledContent("Training", value: "\(total("Training (min)")) min")
                if !written {
                    Chart(week.filter { $0.category == kind }) { item in
                        BarMark(x: .value("Day",item.created,unit: .day), y: .value(kind,Double(item.amount)/(money ? 100 : 1)))
                    }.frame(height: 120).foregroundStyle(.yellow)
                }
            }.id("Last seven days • manual entries")
            Section("New entry • stored on this device") {
                DatePicker("Recorded", selection: $entryDate, in: ...Date.now)
                Picker("Category", selection: Binding(get:{ kind },set:{ kind = $0; value = ""; error = "" })) {
                    ForEach(kinds,id: \.self) { Text($0) }
                }
                if !written { TextField(money ? "USD" : kind,text: $value).keyboardType(.decimalPad) }
                TextField("Notes",text: $note,axis: .vertical).lineLimit(2...10)
                Button("Save entry") { save() }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }.id("New entry • stored on this device")
            Section("History") {
                ForEach(rows.filter { $0.category != "Chat archive" && $0.category != "Balance history" && (search.isEmpty || ($0.category+" "+$0.note).localizedCaseInsensitiveContains(search)) }) { row in
                    VStack(alignment: .leading) {
                        Text(row.created.formatted()).font(.caption).foregroundStyle(.secondary)
                        LabeledContent(row.category, value: ["Income","Expense","Inventory","Net worth","Category limit"].contains(row.category) ? dollars(row.amount) : row.amount == 0 ? "" : row.category == "Weight (lb)" ? (Double(row.amount)/10).formatted() : String(row.amount))
                        if !row.note.isEmpty { Text(row.note).textSelection(.enabled) }
                    }.swipeActions { Button("Delete",role: .destructive) {
                        db.delete(row)
                        do { try db.save() } catch { db.rollback(); self.error = error.localizedDescription }
                    } }
                }
            }.id("History")
        }.modifier(RememberEntry(key:"daily-"+initialCategory.replacingOccurrences(of:"/",with:"-"),active:true,value:Binding(get:{
            SavedEntry(name:note,details:value,date:entryDate,category:kind)
        },set:{ saved in
            note = saved.name; entryDate = min(.now,saved.date ?? entryDate)
            if let selected = saved.category, kinds.contains(selected) { kind = selected }
            value = saved.details
        })))
        .pageIdentity("DailyBook").navigationTitle("Daily log").searchable(text: $search)
    }
    private func save() {
        let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var quantity = 0
        if written {
            guard !clean.isEmpty else { error = "Enter a note."; return }
        } else {
            guard let number = Decimal(string: value, locale: Locale(identifier:"en_US_POSIX")),
                  value.range(of: #"^[0-9]+(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
                  number > 0, number <= 10000000 else { error = "Enter a positive number up to 10 million."; return }
            let scaled = money ? number * 100 : number
            quantity = NSDecimalNumber(decimal: scaled).intValue
            guard Decimal(quantity) == scaled, kind != "Mood (1–10)" || quantity <= 10 else { error = "Check the range and use whole units."; return }
        }
        let expense = ["Vehicle","Travel"].contains(kind)
        let record = DailyRecord(expense ? "Expense" : kind, expense ? kind + " · " + clean : clean, quantity)
        record.created = entryDate
        db.insert(record)
        do { try db.save(); note = ""; value = ""; error = "" }
        catch { db.rollback(); self.error = error.localizedDescription }
    }
}

struct NativeStudio: View {
    @State private var picking = false
    @State private var text = ""
    @State private var message = ""
    @State private var busy = false
    @Environment(\.modelContext) private var db
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Draft" },
           sort: \DailyRecord.created, order: .reverse) private var drafts: [DailyRecord]
    @State private var editing: DailyRecord?
    @State private var savedText = ""
    @State private var pending: DailyRecord?
    @State private var confirmReplace = false
    @State private var exporting = false
    @State private var exportType = UTType.plainText
    @State private var deleteDraft = false
    @State private var document: StudioDocument?

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Menu("Drafts") {
                    NavigationLink("Create graphic or review photo") { CreativeTools() }
                    Button("New document") { choose(nil) }
                    if editing != nil { Button("Delete saved draft",role:.destructive) { deleteDraft = true } }
                    ForEach(drafts) { row in
                        Button(String(row.note.prefix(48)) + " • " + row.created.formatted()) { choose(row) }
                    }
                }
                Spacer()
                Button("Append PDF, text or image") { picking = true }
            }.disabled(busy)
            Text(message).font(.caption)
            TextEditor(text: $text).disabled(busy).accessibilityLabel("Document text")
            Text(text == savedText ? "No unsaved edits" : "Unsaved edits • Save before leaving Studio")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button(editing == nil ? "Save local draft" : "Update draft") { save(copy: false) }
                Spacer()
                Menu("Export") {
                    if editing != nil { Button("Save as new draft") { save(copy: true) } }
                    Button("Plain text file") { export(pdf: false) }
                    Button("JavaScript file") { export(pdf:false,type:.javaScript) }
                    Button("JSON file") {
                        guard (try? JSONSerialization.jsonObject(with:Data(text.utf8),options:.fragmentsAllowed)) != nil else { message = "Invalid JSON."; return }
                        export(pdf:false,type:.json)
                    }
                    Button("PDF document") { export(pdf: true) }
                }
                ShareLink(item: text)
            }.disabled(text.isEmpty || busy)
        }.padding().pageIdentity("NativeStudio").navigationTitle("Studio")
        .confirmationDialog("Delete saved draft? The editor keeps an unsaved copy.",isPresented:$deleteDraft,titleVisibility:.visible) {
            Button("Delete",role:.destructive) {
                guard let row = editing, row.modelContext != nil, row.note == savedText else { message = "Draft changed. Reopen it."; return }
                db.delete(row)
                do { try db.save(); editing = nil; savedText = ""; message = "Saved copy removed." }
                catch { db.rollback(); message = error.localizedDescription }
            }
        }
        .confirmationDialog("Discard unsaved edits?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Discard and continue", role: .destructive) { openPending() }
            Button("Cancel", role: .cancel) { pending = nil }
        }
        .fileExporter(isPresented: $exporting, document: document,
                      contentType: exportType, defaultFilename: "Compass") { result in
            switch result {
            case .success(let url): message = "Exported " + url.lastPathComponent
            case .failure(let error): message = error.localizedDescription
            }
            document = nil
        }
        .fileImporter(isPresented: $picking,allowedContentTypes: [.pdf,.plainText,.jpeg,.png]) { result in
            do {
                let url = try result.get()
                busy = true
                message = "Reading on device…"
                Task {
                    defer { busy = false }
                    do {
                        let extracted = try await Task.detached(priority: .userInitiated) { try Self.read(url) }.value
                        guard !extracted.isEmpty else { message = "No text found. For scans, import a page as an image."; return }
                        let combined = text + (text.isEmpty ? "" : "\n\n") + extracted
                        guard combined.utf8.count <= 500_000 else { throw CocoaError(.fileReadTooLarge) }
                        text = combined
                        message = "\(extracted.count) characters imported."
                    } catch { message = error.localizedDescription }
                }
            } catch { message = error.localizedDescription }
        }
    }

    private func choose(_ draft: DailyRecord?) {
        pending = draft
        if savedText != text { confirmReplace = true }
        else { openPending() }
    }

    private func openPending() {
        editing = pending
        text = pending?.note ?? ""
        savedText = text
        pending = nil
        message = ""
    }

    private func save(copy: Bool) {
        let target: DailyRecord
        if !copy, let editing, editing.modelContext != nil {
            guard editing.note == savedText else { message = "Draft changed. Save as a new draft to keep both."; return }
            target = editing
            target.note = text
        } else {
            target = DailyRecord("Draft", text, 0)
            db.insert(target)
        }
        do {
            try db.save()
            editing = target
            savedText = text
            message = "Saved in Daily log."
        } catch { db.rollback(); message = error.localizedDescription }
    }

    private func export(pdf: Bool, type:UTType = .plainText) {
        let content = text
        busy = true
        message = "Preparing file…"
        Task {
            defer { busy = false }
            do {
                document = try await Task.detached(priority: .userInitiated) {
                    try StudioDocument(text: content, pdf: pdf)
                }.value
                exportType = pdf ? .pdf : type
                message = ""
                exporting = true
            } catch { message = error.localizedDescription }
        }
    }

    nonisolated private static func read(_ url: URL) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.fileSizeKey,.contentTypeKey])
        guard (info.fileSize ?? Int.max) <= 12000000 else { throw CocoaError(.fileReadTooLarge) }
        let output: String
        if info.contentType == .pdf {
            guard let pdf = PDFDocument(url: url), !pdf.isLocked, pdf.pageCount <= 100 else { throw CocoaError(.fileReadCorruptFile) }
            output = pdf.string ?? ""
        } else if info.contentType?.conforms(to: .image) == true {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(url: url,options: [:]).perform([request])
            output = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        } else { output = try String(contentsOf: url,encoding: .utf8) }
        guard output.utf8.count <= 500000 else { throw CocoaError(.fileReadTooLarge) }
        return output
    }
}

