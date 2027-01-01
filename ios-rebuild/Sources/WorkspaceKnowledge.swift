import SwiftUI

struct WorkspaceKnowledge: Decodable {
    let title:String
    let controls:[String]
    let fields:[String]
    let route:Int?
    static let pages:[String:Self] = {
        guard let url = Bundle.main.url(forResource:"WorkspaceIndex",withExtension:"json"),
              let data = try? Data(contentsOf:url),
              let table = try? JSONDecoder().decode([String:Self].self,from:data) else { return [:] }
        return table
    }()
    static func guide(_ key:String) -> Self? {
        pages.values.first(where:{ $0.route != nil && $0.title == key }) ?? pages[key] ?? pages.values.first(where:{ $0.title == key })
    }
    var advice:String {
        if let id = route,let plan = WorkspacePaths.steps[id] { return plan }
        if !fields.isEmpty { return "Start with " + fields.prefix(3).joined(separator:", ") + ". Review the values before applying changes." }
        if let first = controls.first { return "Start with “" + first + "” in " + title + "." }
        return FridayRegistry.hint(for:title)
    }
    static func answer(_ input:String,page:String?) -> String? {
        let question = input.lowercased().trimmingCharacters(in:.whitespacesAndNewlines.union(.punctuationCharacters))
        let form = ["help with this form","what is missing","what do i fill in","help me fill this out","what fields do i need"]
        guard form.contains(question) || ["where am i","what page is this","help here","help with this page","explain this page","what can i do here","what should i do here","show controls","what can you do here","next step here","guide me"].contains(question) else { return nil }
        guard let page else { return "Enable page context in Living Intelligence settings for workspace guidance. I don’t read your form values." }
        guard let item = guide(page) else { return FridayRegistry.hint(for:page) }
        if form.contains(question) && !item.fields.isEmpty {
            return "Check " + item.fields.joined(separator:", ") + ". I can see the field labels, not what you typed."
        }
        let actions = item.controls.prefix(4).joined(separator:" · ")
        return item.title + ". " + item.advice + (actions.isEmpty ? "" : "\nLook for " + actions + ".")
    }
}

extension LivingFriday {
    var visibleGuide:String {
        let name = visibleScreens.last?.1 ?? area
        if let previous = visibleScreens.dropLast().last?.1,
           let id = WorkspaceKnowledge.guide(name)?.route,
           WorkspaceKnowledge.pages[previous]?.route == id { return previous }
        return name
    }
}

// Record only a source-defined page identifier, never the navigation
// title itself, which may contain a person's name or document title.
private struct PageIdentity:ViewModifier {
    let name:String
    @State private var instance = UUID()
    @Environment(\.orbitSession) private var session
    func body(content:Content) -> some View {
        content.environment(\.guideScope,name).onAppear {
            Stability.shared.mark(.navigation,page:name)
            guard let session else { return }
            session.visibleScreens.removeAll { $0.0 == instance }
            session.visibleScreens.append((instance,name))
        }.onDisappear { session?.visibleScreens.removeAll { $0.0 == instance } }
    }
}
extension View {
    func pageIdentity(_ name:String) -> some View { modifier(PageIdentity(name:name)) }
}
