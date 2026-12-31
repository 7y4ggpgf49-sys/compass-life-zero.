import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

private struct StudioFile:FileDocument {
    static var readableContentTypes:[UTType] { [.json] }
    let data:Data
    init(_ theme:StudioTheme) throws {
        var portable = theme
        portable.photo = nil
        data = try JSONEncoder().encode(portable)
    }
    init(configuration:ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw StudioIssue.invalid }
        data = bytes
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:data) }
}

struct AppearanceStudio:View {
    var request = ""
    @ObservedObject private var store = StudioStore.shared
    @Environment(\.colorScheme) private var scheme
    @State private var draft = StudioLayout()
    @State private var expected:UUID?
    @State private var scope = "Global"
    @State private var name = ""
    @State private var source = ""
    @State private var message = ""
    @State private var saved:StudioFile?
    @State private var importing = false
    @State private var exporting = false
    @State private var selection:PhotosPickerItem?
    @State private var photos:[UUID:Data] = [:]
    @State private var previewImage:UIImage?
    @State private var previewID:UUID?
    @State private var photoLoad:UUID?
    @State private var confirming = false
    @State private var idea = ""
    private var loading:Bool { photoLoad != nil }
    private var theme:Binding<StudioTheme> {
        Binding(get:{ draft.local[scope] ?? draft.global },set:{ value in
            if scope == "Global" { draft.global = value } else { draft.local[scope] = value }
        })
    }
    private var dirty:Bool { draft != store.current }
    var body:some View {
        CompassList {
            NavigationLink("Friday appearance") { CinemaStudio() }
            NavigationLink("Agent identities") { CrewDirectory() }
            if store.blocked {
                Text(StudioIssue.unavailable.localizedDescription)
                Button("Retry") { store.reload(); reset() }
            } else {
                Section {
                    scopePicker
                    preview
                    if !message.isEmpty { Text(message).font(.footnote) }
                    if scope != "Global" {
                        Button("Use global style") { draft.local[scope] = nil }.disabled(draft.local[scope] == nil)
                    }
                    Button("Review and apply") { confirming = true }.disabled(!dirty || loading).compassAction()
                }
                NavigationLink("Friday • Living Intelligence") { FridayPreferences() }
                Section("Looks") { presets }
                Section("Appearance") {
                    ThemeControls(theme:theme)
                    photoTools
                    RouteSelection(routes:theme.quick,limit:8,label:"Workspace quick actions")
                    Toggle("Monochrome during Friday Focus or work timer",isOn:$draft.focusPreset)
                    Toggle("Deep Ocean during alert quiet hours",isOn:Binding(get:{draft.quietPreset == true},set:{ draft.quietPreset = $0 }))
                    Toggle("Executive during Project 365 sessions",isOn:Binding(get:{draft.workoutPreset == true},set:{ draft.workoutPreset = $0 }))
                    Picker("Midnight below battery threshold",selection:Binding(get:{draft.batteryLimit ?? 0},set:{ draft.batteryLimit = $0 == 0 ? nil : $0 })) {
                        Text("Off").tag(0)
                        ForEach([10,20,30],id:\.self) { value in Text(String(value)+"% or less").tag(value) }
                    }
                    Text("Battery and Low Power Mode take priority, then quiet hours, focus, workouts and workspace styles.").font(.caption)
                    Toggle("Midnight in Low Power Mode",isOn:$draft.conserve)
                }
                Section("Live Editor") {
                    BoardEditor(layout:$draft)
                    tabEditor
                    fridayEditor
                }
                history
            }
        }
        .navigationTitle("Appearance Studio")
        .toolbar { Button("Apply") { confirming = true }.disabled(!dirty || loading || store.blocked) }
        .onAppear {
            if expected == nil {
                reset()
                if !request.isEmpty {
                    idea = request
                    do { try draft.propose(request); message = "Review Friday’s proposal · "+request }
                    catch { message = "This request is unavailable. No changes applied." }
                }
            }
        }
        .confirmationDialog("Apply reviewed changes to Compass?",isPresented:$confirming,titleVisibility:.visible) {
            Button("Apply layout and appearance") { apply() }
        } message: { Text("Saves all edited scopes and dashboards on this device. Undo is available in History.") }
        .fileExporter(isPresented:$exporting,document:saved,contentType:.json,defaultFilename:"Compass Look") { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in read(result) }
        .onChange(of:scope) { _,_ in
            selection = nil
            source = ""
            photoLoad = nil
        }
        .task(id:selection) { await loadPhoto() }
    }
    private var scopePicker:some View {
        Picker("Editing",selection:$scope) {
            ForEach(["Global","Home","Assistant","Planner","More","Settings"],id:\.self) { Text($0).tag($0) }
            ForEach(WorkspaceEntry.all) { item in Text(item.title).tag(String(item.id)) }
        }.pickerStyle(.navigationLink)
    }
    private var preview:some View {
        let t = theme.wrappedValue
        let photo = t.photo.flatMap { photos[$0] == nil ? nil : $0 }
        let mode = t.scheme(Calendar.current.component(.hour,from:Date())) ?? scheme
        return StudioSample(assistant:draft.face.displayName,board:draft.board)
            .padding()
            .background { StudioBackdrop(theme:t,preview:photo == previewID ? previewImage : nil) }
            .studioTreatment(t,scheme:mode)
            .clipShape(RoundedRectangle(cornerRadius:18,style:.continuous))
            .task(id:photo) {
                previewImage = photo.flatMap { photos[$0] }.flatMap { UIImage(data:$0) }
                previewID = photo
            }
    }
    @ViewBuilder private var presets:some View {
        Menu("Choose preset") {
            ForEach(StudioTheme.names,id:\.self) { preset in
                Button(preset) { theme.wrappedValue = .preset(preset); name = preset+" copy"; source = "" }
            }
            ForEach(draft.library.keys.sorted(),id:\.self) { key in
                Button("Saved · "+key) { if let value = draft.library[key] { theme.wrappedValue = value; source = key; name = key } }
            }
        }
        TextField("Preset name",text:$name)
        Button("Save a copy") { draft.library[name] = theme.wrappedValue; source = name }
            .disabled(!StudioLayout.validName(name) || draft.library[name] != nil || draft.library.count >= 24)
        if !source.isEmpty {
            Button("Update saved preset") { draft.library[source] = theme.wrappedValue }
            Button("Rename to "+name) { let prior = draft.library.removeValue(forKey:source); draft.library[name] = prior; source = name }
                .disabled(!StudioLayout.validName(name) || draft.library[name] != nil)
            Button("Remove saved preset",role:.destructive) { draft.library[source] = nil; source = "" }
        }
        Button("Import preset for review") { importing = true }
        Button("Export current look without photo") {
            do { saved = try StudioFile(theme.wrappedValue); exporting = true } catch { message = error.localizedDescription }
        }
    }
    @ViewBuilder private var photoTools:some View {
        PhotosPicker(selection:$selection,matching:.images) { Label("Background photo",systemImage:"photo") }
        if loading { ProgressView("Preparing background") }
        if theme.wrappedValue.photo != nil {
            Button("Remove photo") { theme.wrappedValue.photo = nil; selection = nil }
            SliderRow(title:"Blur",value:theme.blur,range:0...24)
            SliderRow(title:"Dimming",value:theme.dim)
            Text("Photos stay in encrypted device storage while referenced in history. Pure black hides the photo.").font(.caption)
        }
    }
    private var tabEditor:some View {
        DisclosureGroup("Tab order") {
            ForEach(draft.tabs,id:\.self) { value in
                HStack {
                    Text(["Home","Planner","Assistant","More","Settings"][value])
                    Spacer()
                    StudioMove(items:$draft.tabs,item:value)
                }
            }
        }
    }
    @ViewBuilder private var fridayEditor:some View {
        Picker("Assistant",selection:$draft.face) { ForEach(StudioFace.allCases,id:\.self) { Text($0.displayName) } }
        RouteSelection(routes:$draft.tools,limit:8,label:"Assistant tools")
        TextField("Friday layout request",text:$idea,axis:.vertical)
        Text("Try “use Aurora”, “switch to Voice”, “hide Workload”, “move Goal first” or “open Work dashboard”.").font(.caption)
        Button("Preview request") {
            do { try draft.propose(idea); scope = "Global"; message = "Preview updated. Review before applying." }
            catch { message = "No matching registered layout action. Share a development proposal for new native behavior." }
        }
        if !idea.isEmpty {
            ShareLink(item:"Compass development proposal\n"+String(idea.prefix(1000))+"\nRequires reviewed native implementation, tests and signing.") {
                Text("Share development proposal")
            }
        }
    }
    private var history:some View {
        Section("History · up to 12 versions") {
            Button("Discard preview and reload") { store.reload(); reset() }
            Button("Undo") { restore(store.history.cursor-1) }.disabled(dirty || store.history.cursor == 0)
            Button("Redo") { restore(store.history.cursor+1) }.disabled(dirty || store.history.cursor+1 >= store.history.revisions.count)
            ForEach(store.history.revisions.reversed()) { revision in
                Button("Preview "+revision.date.formatted()) { draft = revision.layout; source = ""; scope = "Global" }
            }
            Button("Preview default layout") { draft = StudioLayout(); source = ""; scope = "Global" }
        }
    }
    private func reset() {
        draft = store.current; expected = store.history.current?.id; source = ""; photos = [:]; selection = nil
        photoLoad = nil; previewImage = nil; previewID = nil
    }
    private func apply() {
        do {
            let items = [draft.global]+Array(draft.local.values)+Array(draft.library.values)
            for id in Set(items.compactMap(\.photo)) {
                if let data = photos[id] { try store.savePhoto(data,id:id) }
                else if store.photo(id) == nil { throw StudioIssue.unavailable }
            }
            try store.apply(draft,expected:expected)
            reset(); message = "Applied and verified on this device."
            if theme.wrappedValue.feedback > 0 {
                UIImpactFeedbackGenerator(style:theme.wrappedValue.feedback == 2 ? .medium : .light).impactOccurred()
            }
        } catch { message = error.localizedDescription }
    }
    private func restore(_ index:Int) {
        do { try store.restore(index); reset(); message = "Restored saved version." } catch { message = error.localizedDescription }
    }
    private func read(_ result:Result<URL,Error>) {
        do {
            let url = try result.get()
            let held = url.startAccessingSecurityScopedResource()
            defer { if held { url.stopAccessingSecurityScopedResource() } }
            guard let bytes = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,bytes <= 32000 else { throw StudioIssue.invalid }
            var item = try JSONDecoder().decode(StudioTheme.self,from:Data(contentsOf:url))
            item.photo = nil
            try item.validate(StudioStore.routes)
            theme.wrappedValue = item; source = ""; message = "Imported into preview."
        } catch { message = error.localizedDescription }
    }
    private func loadPhoto() async {
        guard let selection else { return }
        let key = scope
        let ticket = UUID()
        let initial = theme.wrappedValue.photo
        photoLoad = ticket
        defer { if photoLoad == ticket { photoLoad = nil } }
        do {
            guard let data = try await selection.loadTransferable(type:Data.self) else { throw StudioIssue.invalid }
            let jpeg = try await Task.detached(priority:.utility) { try StudioStore.thumbnail(data) }.value
            guard !Task.isCancelled,photoLoad == ticket,key == scope,initial == theme.wrappedValue.photo else { return }
            let id = UUID()
            photos[id] = jpeg; theme.wrappedValue.photo = id
            let refs = [draft.global]+Array(draft.library.values)+Array(draft.local.values)
            let keep = Set(refs.compactMap(\.photo))
            photos = photos.filter{keep.contains($0.key)}
        } catch { if !Task.isCancelled,photoLoad == ticket { message = error.localizedDescription } }
    }
}

private struct StudioSample:View {
    let assistant:String
    let board:StudioBoard
    @Environment(\.studio) private var theme
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var type

    var body:some View {
        VStack(alignment:.leading,spacing:theme.compact ? 8 : theme.spacing) {
            Label("Live preview",systemImage:"square.3.layers.3d")
                .font(theme.largeHeader ? .title2.weight(.semibold) : .headline)
                .accessibilityAddTraits(.isHeader)
            Text("Friday · "+assistant).foregroundStyle(Color(studio:theme.accent))
            Text(board.title+" · "+board.cards.map(\.rawValue).joined(separator:" → "))
                .font(.callout).fixedSize(horizontal:false,vertical:true)
            if solid || contrast == .increased || theme.contrast {
                Label("Opaque surfaces",systemImage:"circle.lefthalf.filled").font(.footnote)
            }
            if type.isAccessibilitySize {
                Text("Larger text keeps rows expanded.").font(.footnote)
            }
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .padding(theme.compact ? 12 : theme.spacing)
        .compassCard(20,refract:true)
    }
}

private struct SliderRow:View {
    let title:String
    @Binding var value:Double
    var range:ClosedRange<Double> = 0...1
    var body:some View {
        let percent = range == 0...1
        let display = percent ? value.formatted(.percent.precision(.fractionLength(0))) : value.formatted(.number.precision(.fractionLength(0...2)))
        VStack(alignment:.leading,spacing:4) {
            LabeledContent(title,value:display).accessibilityHidden(true)
            Slider(value:$value,in:range,step:percent ? 0.01 : 0.05)
                .frame(minHeight:44)
                .accessibilityLabel(title)
                .accessibilityValue(display)
        }
    }
}
private struct ThemeControls:View {
    @Binding var theme:StudioTheme
    private func color(_ path:WritableKeyPath<StudioTheme,Int>) -> Binding<Color> {
        Binding(get:{Color(studio:theme[keyPath:path])},set:{ value in
            var r:CGFloat = 0,g:CGFloat = 0,b:CGFloat = 0,a:CGFloat = 1
            guard UIColor(value).getRed(&r,green:&g,blue:&b,alpha:&a) else { return }
            func byte(_ x:CGFloat) -> Int { Int((min(1,max(0,x))*255).rounded()) }
            theme[keyPath:path] = byte(r)*65536+byte(g)*256+byte(b)
        })
    }
    var body:some View {
        Picker("Mode",selection:$theme.look) { ForEach(StudioLook.allCases,id:\.self) { Text($0.rawValue) } }
        DisclosureGroup("Colors and atmosphere") {
            ColorPicker("Accent",selection:color(\.accent),supportsOpacity:false)
            ColorPicker("Secondary",selection:color(\.secondary),supportsOpacity:false)
            ColorPicker("Background",selection:color(\.backdrop),supportsOpacity:false)
            SliderRow(title:"Background color",value:$theme.colorWash)
            SliderRow(title:"Gradient",value:$theme.gradient)
            Toggle("Flowing gradient",isOn:$theme.animated)
            Toggle("Ambient particles",isOn:$theme.particles)
            SliderRow(title:"Motion speed",value:$theme.speed,range:0.5...2)
        }
        DisclosureGroup("Glass and cards") {
            Toggle("Override transparency",isOn:Binding(get:{theme.clarity != nil},set:{theme.clarity = $0 ? 0.65 : nil}))
            if theme.clarity != nil { SliderRow(title:"Transparency",value:Binding(get:{theme.clarity ?? 0.65},set:{theme.clarity = $0})) }
            SliderRow(title:"Glass tint",value:$theme.glassTint)
            Picker("Material",selection:$theme.material) { Text("Clear").tag(0); Text("Thin").tag(1); Text("Regular").tag(2) }
            Toggle("Native refraction on supported cards",isOn:$theme.refraction)
            Toggle("Edge highlight",isOn:$theme.border)
            SliderRow(title:"Corner radius",value:$theme.radius,range:4...36)
            SliderRow(title:"Spacing",value:$theme.spacing,range:6...30)
            SliderRow(title:"Elevation",value:$theme.depth,range:0...15)
            SliderRow(title:"Shadow",value:$theme.shadow)
        }
        DisclosureGroup("Reading and controls") {
            Toggle("High contrast surfaces",isOn:$theme.contrast)
            Picker("Row density",selection:$theme.density) {
                ForEach(StudioDensity.allCases,id:\.self) { value in Text(value.rawValue).tag(value) }
            }
            Text("Compact rows retain a 44-point minimum. Accessibility text sizes always expand rows.").font(.footnote)
            Toggle("Prominent headers",isOn:$theme.largeHeader)
            Toggle("Stronger type",isOn:$theme.strong)
            Toggle("Filled symbols",isOn:$theme.filled)
            Picker("Minimum type size",selection:$theme.textScale) { Text("Device").tag(0);Text("Large").tag(1);Text("Larger").tag(2) }
            Picker("Icons",selection:$theme.symbol) { Text("Small").tag(0);Text("Medium").tag(1);Text("Large").tag(2) }
            Picker("Editor haptics",selection:$theme.feedback) { Text("Off").tag(0);Text("Light").tag(1);Text("Medium").tag(2) }
            Picker("Section transitions",selection:Binding(get:{theme.transition ?? .flow},set:{theme.transition = $0})) {
                ForEach(StudioTransition.allCases,id:\.self) { item in Text(item.rawValue).tag(item) }
            }
            Picker("Task chart",selection:$theme.chart) { ForEach(StudioChart.allCases,id:\.self) { Text($0.rawValue) } }
        }
    }
}
