import SwiftUI

struct FridayRegistryGuide: View {
    @Environment(\.orbitSession) private var session
    @AppStorage("friday.bar") private var enabled = true
    @AppStorage("guide.favorites") private var favorites = Data()
    @AppStorage("guide.recent") private var recent = Data()
    @State private var filter = "All"
    private func list(_ data:Data) -> [String] { (try? JSONDecoder().decode([String].self,from:data)) ?? [] }
    private func record(_ phrase:String) {
        recent = (try? JSONEncoder().encode(Array(([phrase] + list(recent).filter { $0 != phrase }).prefix(12)))) ?? recent
    }
    @State private var query:String
    init(search:String = "") { _query = State(initialValue:search) }
    @State private var copied = ""
    var body: some View {
        CompassList {
            Picker("Show",selection:$filter) {
                ForEach(["All","Favorites","Recent"],id:\.self) { Text($0) }
            }.pickerStyle(.segmented)
            if filter == "Favorites" && list(favorites).isEmpty { Text("Hold a command to add it to Favorites.") }
            if filter == "Recent" && list(recent).isEmpty { Text("Copied and drafted examples will appear here.") }
            Text("Tap to copy a phrase. Hold it to prepare a draft with Friday. Each workspace link opens in Compass. Changes to sensitive records and external actions require review.")
            if !copied.isEmpty { Text("Copied • " + copied).font(.caption) }
            ForEach(FridayRegistry.entries,id:\.workspace) { entry in
                let examples = ([entry.summary,entry.example] + entry.additional).filter { phrase in
                    filter == "All" || list(filter == "Recent" ? recent : favorites).contains(phrase)
                }
                if !examples.isEmpty {
                if query.isEmpty || ([entry.title] + examples + entry.aliases).contains(where: { $0.localizedCaseInsensitiveContains(query) }) {
                    Section(entry.title) {
                        ForEach(examples,id:\.self) { phrase in
                            Button { UIPasteboard.general.string = phrase; copied = phrase; record(phrase) } label: {
                                Label(phrase,systemImage:"doc.on.doc")
                            }.contextMenu {
                                Button(list(favorites).contains(phrase) ? "Remove favorite" : "Add favorite") {
                                    var items = list(favorites)
                                    if items.contains(phrase) { items.removeAll { $0 == phrase } } else { items.append(phrase) }
                                    favorites = (try? JSONEncoder().encode(items)) ?? favorites
                                }
                                if let session,enabled,Stability.Service.effects.enabled {
                                    Button("Draft with Friday") {
                                        session.orbitDraft += (session.orbitDraft.isEmpty ? "" : " ") + phrase
                                        record(phrase)
                                        session.compose()
                                    }.disabled(session.busy || session.reviewMessage != nil)
                                }
                                Button("Copy command") { UIPasteboard.general.string = phrase; copied = phrase }
                            }
                        }
                        if entry.workspace != 66, let page = WorkspaceEntry.all.first(where: { $0.id == entry.workspace }) {
                            NavigationLink { page.screen } label: { Label(page.title,systemImage:page.symbol) }
                        }
                    }
                }
            }
            }
        }.pageIdentity("FridayRegistryGuide").navigationTitle("Command guide").searchable(text:$query)
    }
}

private extension FridayRegistry.Entry {
    var additional:[String] {
        switch area {
        case .navigation: return ["Pin Tasks","Open tasks then list urgent tasks"]
        case .tasks: return ["Check my next move","Review my week","Review my last 30 days","Find tasks matching review","Rename task Draft to Outline"]
        case .goals: return ["Find goals matching fitness"]
        case .memory: return ["Save memory I prefer morning meetings","Find memory matching morning"]
        case .health: return ["Save health note Energy improved after resting"]
        case .workouts: return ["Record workout 30 minutes"]
        case .studio: return ["Save studio note Chapter one","Find drafts matching chapter"]
        case .research: return ["Save research note Verify the source date","Find research matching source"]
        case .documents: return ["Index document Project requirements","Find documents matching project"]
        case .workflows: return ["Pause routine Morning","Resume routine Morning"]
        case .notifications: return ["Mark latest alert read"]
        case .focus: return ["Pause timer","Resume timer"]
        case .agents: return ["Find reports matching budget"]
        default: return []
        }
    }
}
