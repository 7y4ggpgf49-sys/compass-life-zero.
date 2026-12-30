import SwiftUI

struct GravityPreview:View {
    @ObservedObject var owner:LivingFriday
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("singularity.diameter") private var size = 48.0
    var body:some View {
        LivingOrb(owner:owner,diameter:min(154,max(80,size*2)),moving:motion,lowPower:FridayLivingLayer.conserve,stage:true)
            .frame(maxWidth:.infinity).background(.ultraThinMaterial)
    }
}

private struct EnergyPicker:View {
    let energy:FridayEnergy
    @AppStorage private var rgb:Int
    init(_ energy:FridayEnergy) {
        self.energy = energy
        _rgb = AppStorage(wrappedValue:energy.rgb,energy.key)
    }
    var body:some View {
        ColorPicker(energy.rawValue.capitalized,selection:Binding(get:{energy.color(rgb)},set:{ value in
            var r:CGFloat = 0,g:CGFloat = 0,b:CGFloat = 0,a:CGFloat = 1
            guard UIColor(value).getRed(&r,green:&g,blue:&b,alpha:&a) else { return }
            func byte(_ x:CGFloat) -> Int { Int((min(1,max(0,x))*255).rounded()) }
            rgb = byte(r)*65536+byte(g)*256+byte(b)
        }),supportsOpacity:false)
    }
}

struct PresenceControls:View {
    @EnvironmentObject private var owner:LivingFriday
    @AppStorage("presence.form") private var form = FridayForm.miniature.rawValue
    @AppStorage("presence.automatic") private var automatic = true
    @AppStorage("presence.still") private var still = false
    @AppStorage("presence.detail") private var detail = 2
    @AppStorage("presence.opacity") private var opacity = 1.0
    @AppStorage("presence.gesture") private var gesture = 0.85
    @AppStorage("presence.expression") private var expression = 0.85
    @AppStorage("presence.turbulence") private var turbulence = 0.7
    @AppStorage("presence.point") private var point = 1.0
    @AppStorage("presence.quality") private var quality = 1
    @AppStorage("presence.panel") private var panel = true
    @AppStorage("presence.preset") private var preset = Data()
    @AppStorage("presence.previous") private var previous = Data()
    @State private var enlarged = false
    @State private var feedback = ""
    private var keys:[String] {
        CinemaLook.keys + ["presence.form","presence.automatic","presence.still","presence.detail","presence.opacity","presence.gesture",
         "presence.expression","presence.turbulence","presence.point","presence.quality","presence.panel",
         "gravity.audio","gravity.travel","gravity.disk","gravity.density","gravity.distort","gravity.strength",
         "gravity.voiceGain","gravity.bubbleSpeed","singularity.diameter","singularity.roam"]
         + FridayEnergy.allCases.map(\.key) + SingularityMood.allCases.map { "gravity.state."+$0.rawValue }
    }
    private func snapshot() throws -> Data {
        let list = UserDefaults.standard.dictionaryRepresentation().filter { keys.contains($0.key) }
        return try PropertyListSerialization.data(fromPropertyList:list,format:.binary,options:0)
    }
    private func restore(_ data:Data?) {
        do {
            var list:[String:Any] = [:]
            if let data {
                guard let saved = try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
                      saved.keys.allSatisfy(keys.contains) else { throw CocoaError(.fileReadCorruptFile) }
                list = saved
            }
            previous = try snapshot()
            for key in keys { UserDefaults.standard.set(list[key],forKey:key) }
            feedback = "Appearance restored. Undo is available."
        } catch { feedback = "Unable to restore this appearance." }
    }
    private func slider(_ title:String,_ value:Binding<Double>,_ range:ClosedRange<Double> = 0...1) -> some View {
        VStack {
            LabeledContent(title,value:value.wrappedValue.formatted(.percent))
            Slider(value:value,in:range,step:0.05).accessibilityLabel(title)
        }
    }
    var body:some View {
        Group {
            Toggle("Adapt to space and activity",isOn:$automatic)
            Picker("Presence",selection:$form) {
                ForEach(FridayForm.allCases,id:\.rawValue) { Text($0.rawValue).tag($0.rawValue) }
            }.disabled(automatic)
            Text("Lock a form by turning off adaptation. Fullscreen stays compact over other workspaces.").font(.caption)
            Button("Open fullscreen presence") { enlarged = true }
                .fullScreenCover(isPresented:$enlarged) { PresenceStage(owner:owner) }
            Picker("Character detail",selection:$detail) {
                Text("Abstract").tag(0); Text("Stylized").tag(1); Text("Hologram").tag(2)
            }
            Picker("Rendering",selection:$quality) { Text("Economy").tag(0); Text("Adaptive").tag(1) }
            Toggle("Still presence",isOn:$still)
            Toggle("Stronger dialogue background",isOn:$panel)
            DisclosureGroup("Expression and particles") {
                slider("Opacity",$opacity,0.4...1)
                slider("Gesture intensity",$gesture)
                slider("Facial expression",$expression)
                slider("Particle size",$point,0.5...2)
                slider("Turbulence",$turbulence)
            }
            DisclosureGroup("Energy colors") {
                ForEach(FridayEnergy.allCases,id:\.rawValue) { EnergyPicker($0) }
            }
            DisclosureGroup("Save and restore") {
                Button("Save current look") {
                    do { preset = try snapshot(); feedback = "Look saved on this device." }
                    catch { feedback = "Could not save this look." }
                }
                Button("Apply saved look") { restore(preset) }.disabled(preset.isEmpty)
                Button("Restore defaults") { restore(nil) }
                Button("Undo last restore") { restore(previous) }.disabled(previous.isEmpty)
                Text(feedback).font(.caption)
            }
        }
    }
}

struct PresenceStage:View {
    @ObservedObject var owner:LivingFriday
    @Environment(\.dismiss) private var dismiss
    @AppStorage("compass.motion") private var motion = true
    var body:some View {
        NavigationStack {
            VStack {
                GeometryReader { geo in
                    LivingOrb(owner:owner,diameter:min(geo.size.width,geo.size.height),moving:motion,
                              lowPower:FridayLivingLayer.conserve,stage:true)
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                if !owner.lastBubble.isEmpty {
                    ScrollView { Text(verbatim:owner.lastBubble).textSelection(.enabled).privacySensitive() }
                        .frame(maxHeight:150)
                    ShareLink(item:owner.lastBubble)
                }
                Button("Return and reply") { dismiss(); owner.compose() }.buttonStyle(.borderedProminent)
            }.padding().navigationTitle("Friday")
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
