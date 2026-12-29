import SwiftUI
import SwiftData

struct CreditLog: View {
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.modelContext) private var db
    @Query(filter:#Predicate<DailyRecord>{ $0.category == "Credit score" },sort:\DailyRecord.created,order:.reverse)
    private var records: [DailyRecord]
    @State private var score = ""
    @State private var source = ""
    @State private var date = Date()
    @State private var message = ""
    @State private var refresh = false
    var body: some View {
        CompassForm {
            if let points = Int(score), (300...850).contains(points) {
                Gauge(value:Double(points),in:300...850) {
                    Text("Manual entry")
                } currentValueLabel: {
                    Text(String(points)).monospacedDigit()
                } minimumValueLabel: { Text("300") } maximumValueLabel: { Text("850") }
                .gaugeStyle(.accessoryLinearCapacity).tint(.blue)
            }
            Section("Manual scores • saved in Daily log") {
                TextField("Score 300–850",text:$score).guideField("Score 300–850",empty:score.isEmpty).keyboardType(.numberPad)
                TextField("Source and scoring model",text:$source).guideField("Source and scoring model",empty:source.isEmpty)
                DatePicker("Date",selection:$date,in:...Date.now,displayedComponents:.date)
                Button("Save score") {
                    guard let value = Int(score), (300...850).contains(value),
                          !source.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
                        message = "Enter a valid score and source."; return
                    }
                    let row = DailyRecord("Credit score",String(source.prefix(120)),value)
                    row.created = date
                    db.insert(row)
                    if save() { score = ""; source = "" }
                }
                Text(message)
                ForEach(records) { row in
                    LabeledContent(row.created.formatted(date:.numeric,time:.omitted)+" • "+row.note,value:String(row.amount))
                        .swipeActions { Button("Delete",role:.destructive) { db.delete(row); _ = save() } }
                }
            }
            Section("Authorized provider") {
                Button("Load history") { Task { await backend.loadScores(refresh:false) } }
                Button("Refresh credit feed") { refresh = true }
                Text(backend.financeMessage)
                ForEach(Array(backend.creditRecords.reversed().enumerated()),id:\.offset) { _,row in
                    LabeledContent(row.date+" • "+row.source+" • "+row.model,value:String(row.score))
                }
            }.disabled(backend.busy || !backend.isConfigured)
        }.pageIdentity("CreditLog").navigationTitle("Credit")
        .confirmationDialog("Request your credit feed from the configured provider? Provider fees may apply.",isPresented:$refresh,titleVisibility:.visible) {
            Button("Refresh") { Task { await backend.loadScores(refresh:true) } }
        }
    }
    private func save() -> Bool {
        do { try db.save(); message = "Saved."; return true }
        catch { db.rollback(); message = error.localizedDescription; return false }
    }
}
