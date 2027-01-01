import SwiftUI
import UniformTypeIdentifiers

@MainActor enum FridayRules {
    static let file = DeviceEnvelope.file("aliases")
    static let sample = """
    # Replace or add your own phrases below.
    deep work = Start a 45 minute focus timer
    study sprint = Start a Pomodoro
    stretch break = Set a local reminder to stretch in 30 minutes
    """
    static func expand(_ phrase:String) -> String {
        guard let text = try? DeviceEnvelope.load(String.self,from:file),
              let rules = try? CommandAliases.parse(text) else { return phrase }
        let key = SpokenAction.normalized(phrase).lowercased()
        return rules[key] ?? phrase
    }
}

private struct SourceCopy:FileDocument {
    static var readableContentTypes:[UTType] { [.plainText] }
    let source:String
    init(_ text:String) { source = text }
    init(configuration:ReadConfiguration) throws {
        source = String(decoding:configuration.file.regularFileContents ?? Data(),as:UTF8.self)
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:Data(source.utf8))
    }
}

struct FridayCodeDesk:View {
    @State private var search = ""
    private var sources:[URL] {
        let folder = Bundle.main.bundleURL.appending(path:"CompassSources",directoryHint:.isDirectory)
        let files = (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
        return files.filter { $0.pathExtension == "swift" && (search.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(search)) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    var body:some View {
        CompassList("FridayCodeDesk",["Live commands", "Native source"]) {
            Section("Live commands") {
                NavigationLink("Live Editor and Appearance Studio") { AppearanceStudio() }
                NavigationLink("Life Setup and layout preview") { LifeSetup() }
                NavigationLink("Edit Friday phrases") { SourceEditor(source:nil) }
                Text("Map your own words to commands. Friday still checks permissions and asks for confirmation.").font(.footnote)
            }.id("Live commands")
            Section("Native source") {
                Text("Edit an encrypted working copy and export it to Files. Swift changes require a new signed build. The installed app stays intact.").font(.footnote)
                ForEach(sources,id:\.lastPathComponent) { file in
                    NavigationLink(file.lastPathComponent) { SourceEditor(source:file) }
                }
                if sources.isEmpty { Text("No matching source files.") }
            }.id("Native source")
        }.pageIdentity("FridayCodeDesk").navigationTitle("Compass code").searchable(text:$search,prompt:"Find a Swift file")
    }
}

private struct SourceEditor:View {
    let source:URL?
    @State private var text = ""
    @State private var original = ""
    @State private var ready = false
    @State private var message = ""
    @State private var showOriginal = false
    @State private var exporting = false
    @State private var reset = false
    @State private var phrase = ""
    @State private var tools = false
    @State private var find = ""
    @State private var replacement = ""
    @State private var beforeReplacement:String?
    @FocusState private var testing:Bool
    @FocusState private var keyboard:Bool
    @Environment(\.scenePhase) private var phase
    private var name:String { source?.lastPathComponent ?? "Friday phrases" }
    private var draft:URL { DeviceEnvelope.file("draft-"+name) }
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            if source == nil {
                HStack {
                    TextField("Test phrase",text:$phrase).focused($testing).textFieldStyle(.roundedBorder)
                    Button("Preview") {
                        do { message = try CommandAliases.parse(text)[SpokenAction.normalized(phrase).lowercased()] ?? "No match" }
                        catch { message = error.localizedDescription }
                    }
                }
            }
            HStack {
                Button(showOriginal ? "Edit draft" : "View original") { keyboard = false; showOriginal.toggle() }
                Spacer()
                Menu("Options") {
                    Button("Find and replace") { tools = true }
                    Button("Check file") {
                        do {
                            if source == nil { message = "\(try CommandAliases.parse(text).count) valid command mappings" }
                            else { message = FridayNavigation.diagnostics(text) + "\nPattern scan only. Compile in Xcode to verify." }
                        } catch { message = error.localizedDescription }
                    }
                    Button("Undo replacement") {
                        if let old = beforeReplacement { text = old; beforeReplacement = nil }
                    }.disabled(beforeReplacement == nil)
                    Button("Export to Files") { exporting = true }
                    Button("Reset draft",role:.destructive) { reset = true }
                }
            }
            ScrollView { Text(message).font(.caption).foregroundStyle(Atlas.accent).frame(maxWidth:.infinity,alignment:.leading) }
                .frame(maxHeight:message.count > 100 ? 106 : 48)
            if showOriginal {
                ScrollView { Text(verbatim:original).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }.font(.system(.caption,design:.monospaced))
            } else {
                TextEditor(text:$text).font(.system(.footnote,design:.monospaced)).focused($keyboard)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().disabled(!ready)
                    .accessibilityLabel(name)
            }
        }.padding(.horizontal).pageIdentity("SourceEditor").navigationTitle(name).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement:.primaryAction) { Button(source == nil ? "Apply" : "Save") { keyboard = false; save(apply:true) }.disabled(!ready || showOriginal) }
            ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("Done") { keyboard = false; testing = false } }
        }
        .onAppear {
            guard !ready else { return }
            do {
                original = try source.map { try String(contentsOf:$0,encoding:.utf8) } ?? FridayRules.sample
                let active = source == nil ? try DeviceEnvelope.load(String.self,from:FridayRules.file) : nil
                text = try DeviceEnvelope.load(String.self,from:draft) ?? active ?? original
                ready = true
                message = source == nil ? "Apply to activate phrases. Drafts save automatically." : "Local working copy • export to rebuild."
            } catch { message = error.localizedDescription }
        }
        .task(id:text) {
            guard ready else { return }
            do { try await Task.sleep(for:.milliseconds(600)); save(apply:false) } catch {}
        }
        .onDisappear { save(apply:false) }
        .onChange(of:phase) { _,next in if next != .active { save(apply:false) } }
        .orbitSheet(isPresented:$tools) {
            NavigationStack {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:14) {
                        TextField("Find exact text",text:$find).textFieldStyle(.roundedBorder)
                        TextField("Replace with",text:$replacement).textFieldStyle(.roundedBorder)
                        if !find.isEmpty {
                            let rows = text.components(separatedBy:"\n")
                            let matches = rows.indices.filter { rows[$0].contains(find) }
                            Text("\(matches.count) matching lines").font(.headline)
                            Button("Replace all in working copy") {
                                applyReplacement(text.replacingOccurrences(of:find,with:replacement))
                            }.compassAction().disabled(matches.isEmpty || find == replacement || !ready)
                            ForEach(matches.prefix(40),id:\.self) { index in
                                let revised = rows[index].replacingOccurrences(of:find,with:replacement)
                                VStack(alignment:.leading,spacing:8) {
                                    Text("Line \(index+1)").font(.caption.bold())
                                    Text(verbatim:"− " + String(rows[index].prefix(240))).foregroundStyle(.secondary)
                                    Text(verbatim:"+ " + String(revised.prefix(240)))
                                    Button("Replace on line \(index+1)") {
                                        var updated = rows
                                        updated[index] = revised
                                        applyReplacement(updated.joined(separator:"\n"))
                                    }.disabled(!ready || revised == rows[index])
                                }.font(.callout.monospaced()).padding().compassCard()
                            }
                            if matches.count > 40 { Text("Preview limited to the first 40 lines. Replace all changes every match.") }
                        }
                    }.padding()
                }.background { CompassSky() }
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .scrollDismissesKeyboard(.interactively)
                .pageIdentity("SourceEditor").navigationTitle("Find and replace")
                .toolbar { Button("Close") { tools = false } }
            }
        }
        .fileExporter(isPresented:$exporting,document:SourceCopy(text),contentType:.plainText,defaultFilename:name) { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .confirmationDialog("Reset to the bundled copy?",isPresented:$reset,titleVisibility:.visible) {
            Button("Reset draft",role:.destructive) { text = original; showOriginal = false; save(apply:false) }
        }
    }
    private func applyReplacement(_ result:String) {
        beforeReplacement = text
        text = result
        message = "Updated draft. Undo replacement is available under Options."
        showOriginal = false
        tools = false
    }
    private func save(apply:Bool) {
        guard ready else { return }
        do {
            try DeviceEnvelope.save(text,to:draft)
            guard apply else { return }
            if source == nil {
                let rules = try CommandAliases.parse(text)
                try DeviceEnvelope.save(text,to:FridayRules.file)
                message = "\(rules.count) Friday phrases active."
            } else { message = "Saved on this device." }
        } catch { message = error.localizedDescription }
    }
}
