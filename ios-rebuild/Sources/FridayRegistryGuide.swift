import SwiftUI

struct FridayRegistryGuide: View {
    @Environment(\.orbitSession) private var session
    @AppStorage("friday.bar") private var enabled = true
    @State private var query = ""
    @State private var copied = ""
    var body: some View {
        CompassList {
            Text("Tap to copy a phrase. Hold it to prepare a draft with Friday. Each workspace link opens in Compass. Changes to sensitive records and external actions require review.")
            if !copied.isEmpty { Text("Copied • " + copied).font(.caption) }
            ForEach(FridayRegistry.entries,id:\.workspace) { entry in
                let examples = [entry.summary,entry.example] + entry.additional
                if query.isEmpty || ([entry.title] + examples + entry.aliases).contains(where: { $0.localizedCaseInsensitiveContains(query) }) {
                    Section(entry.title) {
                        ForEach(examples,id:\.self) { phrase in
                            Button { UIPasteboard.general.string = phrase; copied = phrase } label: {
                                Label(phrase,systemImage:"doc.on.doc")
                            }.contextMenu {
                                if let session,enabled {
                                    Button("Draft with Friday") {
                                        session.orbitDraft += (session.orbitDraft.isEmpty ? "" : " ") + phrase
                                        session.compose()
                                    }.disabled(session.busy || session.reviewMessage != nil)
                                }
                                Button("Copy command") { UIPasteboard.general.string = phrase; copied = phrase }
                            }
                        }
                        if entry.workspace != 66, let page = WorkspaceEntry.all.first(where: { $0.id == entry.workspace }) {
                            NavigationLink { page.screen } label: { Label(page.title,systemImage:page.icon) }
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
        case .tasks: return ["Find tasks matching review","Rename task Draft to Outline"]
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
