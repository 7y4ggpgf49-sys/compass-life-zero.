import SwiftUI

struct WorkspaceJourney:ViewModifier {
    @Environment(\.guidedTarget) private var target
    let key:String
    let stops:[String]
    @AppStorage("compass.journey.first") private var bookmarks = Data()
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.studio) private var theme
    @AppStorage("compass.motion") private var motion = true
    private var jump:Animation? {
        if reduced || !motion || theme.transition == StudioTransition.none { return nil }
        return theme.transition == .quick ? .easeOut(duration:0.14) : .easeInOut(duration:0.25)
    }
    @State private var selection = ""
    @State private var restored = false
    @Environment(\.orbitSession) private var owner
    private var saved:[String:String] {
        (try? JSONDecoder().decode([String:String].self,from:bookmarks)) ?? [:]
    }
    private func toggle(_ stop:String) {
        var items = saved
        items[key] = items[key] == stop ? nil : stop
        if let data = try? JSONEncoder().encode(items) { bookmarks = data }
    }
    func body(content:Content) -> some View {
        if stops.count < 2 && target?.fieldLine == nil { content }
        else {
            ScrollViewReader { proxy in
                content.safeAreaInset(edge:.top,spacing:0) {
                    ScrollView(.horizontal) {
                        HStack(spacing:12) {
                            ForEach(stops,id:\.self) { label in
                                Button {
                                    selection = label
                                    withAnimation(jump) {
                                        proxy.scrollTo(label,anchor:.top)
                                    }
                                } label: {
                                    HStack(spacing:5) {
                                        if saved[key] == label { Image(systemName:"bookmark.fill") }
                                        Text(verbatim:String(label.components(separatedBy:" • ").first ?? label))
                                    }.font(.subheadline.weight(.medium))
                                        .padding(.horizontal,12).frame(minHeight:44)
                                        .background(selection == label ? Color.accentColor.opacity(0.14) : .clear,in:Capsule())
                                }.buttonStyle(.plain)
                                    .contextMenu {
                                        Button(saved[key] == label ? "Clear starting section" : "Start here next time") { toggle(label) }
                                    }
                                    .accessibilityHint("Jump to section. Hold to choose where this page opens.")
                                    .accessibilityAddTraits(selection == label ? .isSelected : [])
                            }
                        }.padding(.horizontal)
                    }.scrollIndicators(.hidden).background(.thinMaterial)
                }
                .onAppear { owner?.jumpTargets[key] = stops }
                .onDisappear { owner?.jumpTargets.removeValue(forKey:key) }
                .task {
                    if let item = target,item.fieldLine != nil {
                        await Task.yield()
                        guard !Task.isCancelled else { return }
                        proxy.scrollTo("guide."+item.id,anchor:.center)
                        return
                    }
                    guard !restored,let stop = saved[key],stops.contains(stop) else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    restored = true
                    selection = stop
                    proxy.scrollTo(stop,anchor:.top)
                }
                .onReceive(NotificationCenter.default.publisher(for:.orbitJump)) { notice in
                    guard let name = notice.object as? String,stops.contains(name),
                          owner?.visibleGuide == key else { return }
                    selection = name
                    withAnimation(jump) { proxy.scrollTo(name,anchor:.top) }
                }
            }
        }
    }
}

extension Notification.Name {
    static let orbitJump = Notification.Name("CompassLocalSectionJump")
}

// Only the label and blank/nonblank status of an explicitly tagged field
// can enter local guidance. No entry value is retained or sent to a model.
private struct FieldPresence:ViewModifier {
    @Environment(\.guidedTarget) private var target
    let label:String
    let empty:Bool
    let file:String
    let line:Int
    @FocusState private var focused:Bool
    @State private var id = UUID()
    @Environment(\.orbitSession) private var owner
    @Environment(\.guideScope) private var scope
    @AppStorage("singularity.page") private var consent = false
    func body(content:Content) -> some View {
        Group {
            if let target,target.matchesField(file:file,line:line) {
                content.focused($focused)
                    .overlay {
                        RoundedRectangle(cornerRadius:8).stroke(Color.accentColor,lineWidth:2)
                            .padding(-4).allowsHitTesting(false).accessibilityHidden(true)
                    }
                    .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { rect in
                        if !rect.isEmpty { owner?.attention = .init(id:id,frame:rect) }
                    }
                    .onDisappear { if owner?.attention?.id == id { owner?.attention = nil } }
                    .accessibilityHint("Current guided field")
                    .id("guide."+target.id)
                    .task { await Task.yield();if !Task.isCancelled { focused = true } }
            } else { content }
        }
        .onChange(of:empty && consent,initial:true) { _,blank in
            owner?.emptyFields[id] = blank ? (scope,label) : nil
        }.onAppear { if consent && empty { owner?.emptyFields[id] = (scope,label) } }
            .onDisappear { owner?.emptyFields.removeValue(forKey:id) }
    }
}
extension View {
    func guideField(_ label:String,empty:Bool,file:String = #fileID,line:Int = #line) -> some View {
        modifier(FieldPresence(label:label,empty:empty,file:file,line:line))
    }
}

extension LivingFriday {
    func guideInteraction(_ input:String) -> String? {
        let key = input.lowercased().trimmingCharacters(in:.whitespacesAndNewlines.union(.punctuationCharacters))
        if ["what is missing","what do i fill in","help me fill this out","help with this form"].contains(key) {
            let labels = Set(emptyFields.values.filter { $0.0 == visibleGuide }.map { $0.1 }).sorted()
            if !labels.isEmpty {
                return "These visible fields are blank: " + labels.joined(separator:", ") + ". Some can be optional. I can help you choose what to enter."
            }
        }
        guard key.hasPrefix("jump to ") else { return nil }
        let phrase = String(key.dropFirst(8))
        let matches = jumpTargets[visibleGuide,default:[]].filter {
            !$0.isEmpty && !phrase.isEmpty && $0.localizedCaseInsensitiveContains(phrase)
        }
        guard matches.count == 1, let match = matches.first else {
            return "Choose one of the section names on this page."
        }
        NotificationCenter.default.post(name:.orbitJump,object:match)
        return "Jumping to " + match + "."
    }
}

private struct GuideScope:EnvironmentKey {
    static let defaultValue = ""
}
extension EnvironmentValues {
    var guideScope:String {
        get { self[GuideScope.self] }
        set { self[GuideScope.self] = newValue }
    }
}
