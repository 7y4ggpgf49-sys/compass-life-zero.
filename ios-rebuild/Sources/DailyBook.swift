import SwiftUI
import SwiftData
import Charts
import PDFKit
import UniformTypeIdentifiers
import Vision
import UIKit

@Model final class DailyRecord {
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
    private let kinds = ["Expense","Income","Water (oz)","Protein (g)","Sleep (min)","Training (min)","Mood (1–10)","Journal","Draft"]
    private var money: Bool { kind == "Expense" || kind == "Income" }
    private var written: Bool { kind == "Journal" || kind == "Draft" }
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
        Form {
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
            }
            Section("New entry • stored on this device") {
                Picker("Category", selection: $kind) {
                    ForEach(kinds,id: \.self) { Text($0) }
                }.onChange(of: kind) { _,_ in value = ""; error = "" }
                if !written { TextField(money ? "USD" : kind,text: $value).keyboardType(.decimalPad) }
                TextField("Notes",text: $note,axis: .vertical).lineLimit(2...10)
                Button("Save entry") { save() }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            Section("History") {
                ForEach(rows.filter { search.isEmpty || ($0.category+" "+$0.note).localizedCaseInsensitiveContains(search) }) { row in
                    VStack(alignment: .leading) {
                        Text(row.created.formatted()).font(.caption).foregroundStyle(.secondary)
                        LabeledContent(row.category, value: ["Income","Expense"].contains(row.category) ? dollars(row.amount) : row.amount == 0 ? "" : String(row.amount))
                        if !row.note.isEmpty { Text(row.note).textSelection(.enabled) }
                    }.swipeActions { Button("Delete",role: .destructive) {
                        db.delete(row)
                        do { try db.save() } catch { db.rollback(); self.error = error.localizedDescription }
                    } }
                }
            }
        }.navigationTitle("Daily log").searchable(text: $search)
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
        db.insert(DailyRecord(kind, clean, quantity))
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
    var body: some View {
        VStack(alignment: .leading) {
            Button("Import PDF, text or image") { picking = true }.disabled(busy)
            Text(message).font(.caption)
            TextEditor(text: $text).disabled(busy)
            HStack {
                Button("Save local draft") {
                    db.insert(DailyRecord("Draft",text,0))
                    do { try db.save(); message = "Saved in Daily log." }
                    catch { db.rollback(); message = error.localizedDescription }
                }
                Spacer()
                ShareLink(item: text)
            }.disabled(text.isEmpty || busy)
        }.padding().navigationTitle("Studio")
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
                        text += (text.isEmpty ? "" : "\n\n") + extracted
                        message = "\(extracted.count) characters imported."
                    } catch { message = error.localizedDescription }
                }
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
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

