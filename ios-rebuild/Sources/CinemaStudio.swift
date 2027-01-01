import SwiftUI
import UniformTypeIdentifiers

/// A portable whitelist of cosmetic values. Imports cannot set authorization,
/// voice capture, network, workflow or assistant execution preferences.
struct CinemaLook:Codable,Identifiable {
    var id = UUID(),version = 1,name = "Custom Appearance"
    var hue = 0xFFD27A,secondary = 0x183446,material = 0
    var eyes = 0.5,hair = 0.25,face = 0.5,pace = 1.0,density = 0.7,light = 0.82
    var dialogue = "Automatic",opacity = 0.68,type = 1.0
    var form = FridayForm.miniature.rawValue,automatic = true
    static let styles = ["Automatic","Glass","Holographic","Subtitles"]
    static let keys = ["cinema.surface","cinema.accent","cinema.eyes","cinema.hair","cinema.face","cinema.motion","cinema.dialogue","cinema.glass","cinema.type","cinema.profile","cinema.rate"]
    static let presets = [
        Self(name:"Golden Hologram",material:2),
        Self(name:"Obsidian Synthetic",hue:0xADCCE8,secondary:0x11172A,material:1,hair:0.08,density:0.26),
        Self(name:"Pure Energy",material:2,density:1,form:FridayForm.ambient.rawValue,automatic:false),
        Self(name:"Quantum Hologram",hue:0x9ACFFF,secondary:0x6D57B5,material:2,pace:1.2,dialogue:"Holographic"),
        Self(name:"Studio portrait",secondary:0x37303D,hair:0.4,density:0.05,dialogue:"Subtitles",form:FridayForm.portrait.rawValue,automatic:false),
        Self(name:"Liquid Glass",hue:0xBDEDF7,secondary:0x48729A,material:3,dialogue:"Glass",opacity:0.5),
        Self(name:"Celestial Intelligence",hue:0xD2ABFF,secondary:0x283D6C,material:2,hair:0.64,density:0.92),
        Self(name:"Midnight Gold",secondary:0x120E22,material:1,pace:0.84),
        Self(name:"Minimal Companion",density:0,form:FridayForm.minimal.rawValue,automatic:false)
    ]
    var valid:Bool {
        version == 1 && !name.isEmpty && name.count <= 60 && (0...0xFFFFFF).contains(hue) && (0...0xFFFFFF).contains(secondary) &&
        (0...3).contains(material) && [eyes,hair,face,density,light,opacity].allSatisfy{(0...1).contains($0)} &&
        (0.5...1.5).contains(pace) && (0.85...1.4).contains(type) && Self.styles.contains(dialogue) && FridayForm(rawValue:form) != nil
    }
}
private struct LookFile:FileDocument {
    static let readableContentTypes:[UTType] = [.json]
    let value:CinemaLook
    init(value:CinemaLook) { self.value = value }
    init(configuration:ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:try JSONEncoder().encode(value))
    }
}

struct CinemaStudio:View {
    @EnvironmentObject private var owner:LivingFriday
    @AppStorage("cinema.profile") private var profile = FrameProfile.automatic.rawValue
    @AppStorage("cinema.rate") private var hz = 60
    @AppStorage("cinema.surface") private var material = 2
    @AppStorage("cinema.accent") private var secondary = 0x183446
    @AppStorage("cinema.face") private var face = 0.5
    @AppStorage("cinema.eyes") private var eyes = 0.5
    @AppStorage("cinema.hair") private var hair = 0.25
    @AppStorage("cinema.motion") private var speed = 1.0
    @AppStorage("cinema.dialogue") private var mode = "Automatic"
    @AppStorage("cinema.glass") private var glass = 0.68
    @AppStorage("cinema.type") private var type = 1.0
    @AppStorage("presence.form") private var form = FridayForm.miniature.rawValue
    @AppStorage("presence.automatic") private var automatic = true
    @AppStorage("presence.still") private var still = false
    @AppStorage("presence.color.signature") private var hue = 0xFFD27A
    @AppStorage("gravity.disk") private var light = 0.82
    @AppStorage("gravity.density") private var density = 0.7
    @AppStorage("cinema.looks") private var data = Data()
    @AppStorage("cinema.rollback") private var previous = Data()
    @State private var name = "Custom Appearance"
    @State private var exporting = false
    @State private var importing = false
    @State private var feedback = ""
    @State private var proposed:CinemaLook?
    private var looks:[CinemaLook]? {
        if data.isEmpty { return [] }
        return try? JSONDecoder().decode([CinemaLook].self,from:data)
    }
    private var current:CinemaLook {
        CinemaLook(name:name,hue:hue,secondary:secondary,material:material,eyes:eyes,hair:hair,face:face,pace:speed,density:density,light:light,dialogue:mode,opacity:glass,type:type,form:form,automatic:automatic)
    }
    private func apply(_ look:CinemaLook) {
        guard look.valid else { feedback = "Unsupported appearance.";return }
        var old = current
        old.name = "Previous appearance"
        guard let backup = try? JSONEncoder().encode(old) else { return }
        previous = backup
        name = look.name;hue = look.hue;secondary = look.secondary;material = look.material
        face = look.face;eyes = look.eyes;hair = look.hair;speed = look.pace
        density = look.density;light = look.light;mode = look.dialogue;glass = look.opacity
        type = look.type;form = look.form;automatic = look.automatic
        feedback = "Applied "+look.name
    }
    private func palette(_ title:String,_ color:Binding<Int>) -> some View {
        ColorPicker(title,selection:Binding(get:{FridayEnergy.signature.color(color.wrappedValue)},set:{value in
            var r:CGFloat = 0,g:CGFloat = 0,b:CGFloat = 0,a:CGFloat = 0
            guard UIColor(value).getRed(&r,green:&g,blue:&b,alpha:&a) else { return }
            func byte(_ v:CGFloat)->Int { Int((255*max(0,min(1,v))).rounded()) }
            color.wrappedValue = byte(r)*65536+byte(g)*256+byte(b)
        }),supportsOpacity:false)
    }
    private func adjust(_ title:String,_ binding:Binding<Double>,_ range:ClosedRange<Double> = 0...1) -> some View {
        VStack(alignment:.leading) {
            Text(title).font(.caption)
            Slider(value:binding,in:range,step:0.05).accessibilityLabel(title)
        }
    }
    private var library:some View {
        Section("Looks") {
            Menu("Choose a preset") {
                ForEach(CinemaLook.presets) { look in Button(look.name) { apply(look) } }
            }
            if let looks {
                ForEach(looks) { look in Button(look.name) { apply(look) } }
            } else { Text("Saved looks could not be decoded. Preserved for recovery.") }
            TextField("New look name",text:$name)
            Button("Save a copy") {
                guard var saved = looks,current.valid,saved.count < 50 else { feedback = "Use a short name. Up to 50 saved copies.";return }
                saved.append(current)
                if let bytes = try? JSONEncoder().encode(saved) { data = bytes;feedback = "Saved "+name }
            }
            Button("Undo last application") {
                if let look = try? JSONDecoder().decode(CinemaLook.self,from:previous) { apply(look) }
            }.disabled(previous.isEmpty)
            Button("Export look") { exporting = true }.disabled(!current.valid)
            Button("Import look for review") { importing = true }
            Text(feedback)
        }
    }
    var body:some View {
        Form {
            GravityPreview(owner:owner)
            Button("Reset visual settings") {
                apply(CinemaLook());profile = FrameProfile.balanced.rawValue;still = true
                UserDefaults.standard.set(48.0,forKey:"singularity.diameter")
                UserDefaults.standard.set(false,forKey:"singularity.roam")
            }
            Toggle("Still presence",isOn:$still)
            library
            Section("Figure") {
                Picker("Surface",selection:$material) {
                    Text("Studio").tag(0);Text("Synthetic").tag(1);Text("Hologram").tag(2);Text("Liquid Glass").tag(3)
                }
                palette("Signature", $hue);palette("Clothing",$secondary)
                adjust("Ribbon width",$face);adjust("Core aperture",$eyes);adjust("Filament highlights",$hair)
                adjust("Movement speed",$speed,0.5...1.5);adjust("Key light",$light);adjust("Particles",$density)
            }
            Section("Dialogue") {
                Picker("Presentation",selection:$mode) { ForEach(CinemaLook.styles,id:\.self) { Text($0) } }
                adjust("Glass opacity",$glass)
                adjust("Text scale",$type,0.85...1.4)
            }
            Section("Rendering") {
                Picker("Profile",selection:$profile) { ForEach(FrameProfile.allCases,id:\.rawValue) { p in Text(p.rawValue).tag(p.rawValue) } }
                if profile == FrameProfile.custom.rawValue { Stepper("Up to \(hz) FPS",value:$hz,in:15...120,step:15) }
                Text("Refresh targets depend on display, accessibility, heat, battery and system limits.")
            }
        }
        .navigationTitle("Friday appearance").scrollDismissesKeyboard(.interactively)
        .fileExporter(isPresented:$exporting,document:LookFile(value:current),contentType:.json,defaultFilename:"Friday-look") { result in
            if case .failure = result { feedback = "Export failed." }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            do {
                let url = try result.get()
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                guard let size = try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,size < 16384 else { throw CocoaError(.fileReadTooLarge) }
                let look = try JSONDecoder().decode(CinemaLook.self,from:Data(contentsOf:url))
                guard look.valid else { throw CocoaError(.fileReadCorruptFile) }
                proposed = look
            } catch { feedback = "Could not read this cosmetic preset. No settings changed." }
        }
        .confirmationDialog("Apply imported appearance?",isPresented:Binding(get:{proposed != nil},set:{if !$0 {proposed = nil}}),presenting:proposed) { look in
            Button("Apply "+look.name) { apply(look) }
        }
    }
}
