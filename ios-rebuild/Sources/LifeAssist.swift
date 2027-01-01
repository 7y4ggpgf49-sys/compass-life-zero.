import SwiftUI
import SwiftData

struct LifeAssist: View {
    @Binding var entry:LifeEntry
    @Binding var draft:String
    @EnvironmentObject private var api:CompassBackend
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Life projects" }) private var records:[DailyRecord]
    @State private var tone = "Warm"
    @State private var occasion = "Birthday"
    @State private var publicBrief = ""
    @State private var year = ""
    @State private var make = ""
    @State private var model = ""
    @State private var result = ""
    @State private var busy = false
    private var previous:[LifeEntry] { records.compactMap { LifeEntry.decode($0) }.filter { $0.id != entry.id } }
    private var prompt:String {
        "Create three distinct photo concepts for \(publicBrief). For each include composition, lighting, camera settings, prop, color palette, accessible setup and a three shot sequence."
    }
    var body: some View {
        Section("Project assistant") {
            if [.job,.training,.price,.article,.rent,.trip,.ride,.stay,.stop,.service,.oil].contains(entry.kind) {
                NavigationLink("Discover and monitor public sources") { LifeDiscovery(entry:$entry) }
            }
            if [.person,.conversation,.checkIn,.promise].contains(entry.kind) { relationships }
            if entry.kind == .job {
                Button("Analyze requirements and skill gaps") {
                    result = LifeWorkflows.job(entry,posting:LifeBrief.readable(entry["Posting"]+"\n"+entry.notes))
                }
            }
            if entry.kind == .article {
                Button("Classify claim and review evidence") {
                    let items = previous + [entry]
                    let claims = [entry["Claim"]] + Array(LifeWorkflows.sentences(LifeBrief.readable(entry.notes)).prefix(8))
                    result = claims.filter { !$0.isEmpty }.map { $0+"\n"+LifeWorkflows.assessment($0,evidence:items) }.joined(separator:"\n\n")
                    if result.isEmpty { result = "Add a claim or source notes first." }
                }
                Text("Checks matching claims and your evidence labels across records. Wording and source counts alone cannot establish truth.").font(.caption)
            }
            if entry.kind.acceptsFile || entry.kind == .price {
                Button("Extract headings, links, dates and costs") {
                    let html = String(entry.notes.prefix(100_000))
                    result = LifeWorkflows.extraction(html,readable:LifeBrief.readable(html))
                }.disabled(entry.notes.isEmpty)
            }
            if entry.kind == .shoot {
                TextField("Public subject, mood and constraints",text:$publicBrief,axis:.vertical)
                Text(verbatim:prompt).font(.caption)
                Button("Send displayed prompt to creative AI") { Task { await generate() } }
                    .disabled(publicBrief.isEmpty || prompt.utf16.count > 300 || busy)
                Text("Uses the configured reasoning provider. Exclude client details. Check camera settings on location.").font(.caption)
                Button("Build local shot sequence") {
                    let subject = entry["Subject"].isEmpty ? entry.title : entry["Subject"]
                    result = ["Establish \(entry["Location"]) with \(subject) framed by foreground details.",
                              "Use \(entry["Light"]) as side light. Hold exposure on highlights and bracket a silhouette.",
                              "Photograph hands or textures against a simple background to convey \(entry["Mood"]).",
                              "Repeat the main shot with motion blur and a second frame with a faster shutter.",
                              "Finish with a vertical portrait and horizontal negative space for titles."].joined(separator:"\n")
                }
                if !result.isEmpty { Button("Append to shot list") { entry["Shot list"] += "\n"+result } }
            }
            if [.service,.oil].contains(entry.kind) { vehicle }
            if busy { ProgressView() }
            if !result.isEmpty {
                Text(verbatim:result).textSelection(.enabled)
                Button("Use as editable draft") { draft = result }
                Button("Append to notes") { entry.notes += "\n"+result; result = "" }
            }
        }
    }
    @ViewBuilder private var relationships:some View {
        if entry.kind == .person {
            LifeFill(field:"occasion",target:$occasion)
                TextField("Occasion",text:$occasion).guideField("Occasion",empty:occasion.isEmpty)
            Button("Match gifts to interests and spending limit") { result = LifeWorkflows.gifts(entry,occasion:occasion) }
        }
        Picker("Message style",selection:$tone) {
            ForEach(["Warm","Direct","Repair"],id:\.self) { Text($0) }
        }
        Text("Use a separate group for each relationship. The draft can draw on the latest conversation and open promise in that group. Review before sharing.").font(.caption)
        Button("Draft follow-up on this device") { result = LifeWorkflows.communication(entry,related:previous,tone:tone) }
    }
    @ViewBuilder private var vehicle:some View {
        Button("Review symptoms and diagnostic codes") { result = LifeWorkflows.vehicle(entry["Symptoms"]+"\n"+entry.notes) }
        TextField("US model year",text:$year).guideField("US model year",empty:year.isEmpty).keyboardType(.numberPad)
        TextField("Make",text:$make).guideField("Make",empty:make.isEmpty)
        TextField("Model",text:$model).guideField("Model",empty:model.isEmpty)
        Button("Check US recalls with NHTSA") { Task { await recalls() } }
            .disabled(busy || !(1966...2100).contains(Int(year) ?? 0) || make.isEmpty || model.isEmpty)
        Text("Sends year, make and model only. Confirm open campaigns by VIN with the manufacturer.").font(.caption)
    }
    private func generate() async {
        busy = true
        defer { busy = false }
        do {
            let answer:CompassChatReply = try await api.post("/agents/think",body:["topic":prompt,"confirm":"ANALYZE PUBLIC TOPIC","allowFallback":false])
            result = answer.answer
        } catch { result = error.localizedDescription }
    }
    private struct Recalls: Decodable {
        struct Notice:Decodable {
            let NHTSACampaignNumber:String?
            let Component:String?
            let Summary:String?
            let Remedy:String?
        }
        let results:[Notice]
    }
    private func recalls() async {
        busy = true
        defer { busy = false }
        var parts = URLComponents(string:"https://api.nhtsa.gov/recalls/recallsByVehicle")
        parts?.queryItems = [URLQueryItem(name:"make",value:make),URLQueryItem(name:"model",value:model),URLQueryItem(name:"modelYear",value:year)]
        guard let url = parts?.url else { result = "Check vehicle information."; return }
        let label = "\(year) \(make) \(model)"
        do {
            let session = URLSession(configuration:.ephemeral)
            defer { session.finishTasksAndInvalidate() }
            let (data,response) = try await session.data(for:URLRequest(url:url,timeoutInterval:18))
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count < 5_000_000 else { throw URLError(.badServerResponse) }
            let notices = try JSONDecoder().decode(Recalls.self,from:data).results
            let details = notices.prefix(10).map { item in
                [item.NHTSACampaignNumber,item.Component,item.Summary,item.Remedy].compactMap { $0 }.joined(separator:"\n")
            }
            result = (["NHTSA • \(label) • \(notices.count) model recalls • showing up to ten. Check VIN eligibility separately."] + details).joined(separator:"\n\n")
        } catch { result = "Recall data unavailable. Check the year, make and model or visit nhtsa.gov/recalls." }
    }
}
