import SwiftUI
import LocalAuthentication

enum RememberedDevice {
    struct Registration:Codable {
        let label:String
        let until:Date
    }
    static let url = DeviceEnvelope.file("remember-device")
    static var current:Registration? {
        guard let record = try? DeviceEnvelope.load(Registration.self,from:url), record.until > Date() else { return nil }
        return record
    }
    static var active:Bool { current != nil }
}

struct RememberDevicePanel:View {
    @AppStorage("compass.device.days") private var days = 30
    @State private var record = RememberedDevice.current
    @State private var status = ""
    @State private var busy = false
    var body:some View {
        Group {
            if let record {
                LabeledContent(record.label,value:record.until.formatted(date:.abbreviated,time:.omitted))
                Button("Forget this device",role:.destructive) {
                    do {
                        try DeviceEnvelope.remove(RememberedDevice.url)
                        self.record = nil
                        status = "Automatic unlock prompts disabled."
                    } catch { status = error.localizedDescription }
                }
            } else {
                Picker("Remember for",selection:$days) {
                    ForEach([1,7,30,90],id:\.self) { Text("\($0) days").tag($0) }
                }
                Button("Remember this device") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            let context = LAContext()
                            guard try await context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Remember this device for automatic unlock prompts") else { return }
                            let value = RememberedDevice.Registration(label:UIDevice.current.model,until:Date().addingTimeInterval(Double(days)*86400))
                            try DeviceEnvelope.save(value,to:RememberedDevice.url)
                            record = value
                            status = "Device remembered."
                        } catch { status = error.localizedDescription }
                    }
                }.disabled(busy)
            }
            Text("Compass will automatically prompt for Face ID or your passcode when you return on this device. Manual lock still requires an explicit unlock. Disconnect services in Connections to remove credentials.").font(.caption)
            if !status.isEmpty { Text(status).font(.caption) }
        }
    }
}

@MainActor final class FridayLocation:ObservableObject {
    static let shared = FridayLocation()
    @Published var area:String?
}
struct FridayAccess:ViewModifier {
    let tab:Int
    @AppStorage("friday.bar") private var enabled = true
    @ObservedObject private var area = FridayLocation.shared
    @State private var show = false
    @State private var code = false
    @State private var nestedCode = false
    private var location:String {
        switch tab {
        case 1: return "Planner"
        case 3: return area.area ?? "More"
        case 4: return "Settings"
        default: return "Home"
        }
    }
    func body(content:Content) -> some View {
        content.safeAreaInset(edge:.top,spacing:0) {
            if enabled && tab != 2 {
                HStack {
                    Button { show = true } label: {
                        HStack { FridayWave().frame(width:54,height:30); Text("Ask Friday").font(.headline) }
                            .frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
                    }
                    Button { code = true } label: {
                        Image(systemName:"chevron.left.forwardslash.chevron.right").frame(width:48,height:44)
                    }.accessibilityLabel("Edit Friday phrases and Compass code")
                }.buttonStyle(.plain).foregroundStyle(Atlas.gold).padding(.horizontal,20).background(.black)
                .overlay(alignment:.bottom) { Rectangle().fill(Atlas.gold.opacity(0.32)).frame(height:1) }
            }
        }
        .sheet(isPresented:$show) {
            VStack(spacing:0) {
                HStack {
                    Button("Code") { nestedCode = true }
                    Spacer()
                    Button("Done") { show = false }
                }.padding(.horizontal).frame(minHeight:44)
                AssistantScreen(startContext:location,leaveOverlay:{show = false})
            }.tint(Atlas.gold)
            .sheet(isPresented:$nestedCode) { editor }
        }
        .sheet(isPresented:$code) { editor }
    }
    private var editor:some View {
        NavigationStack {
            FridayCodeDesk().toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { nestedCode = false; code = false } } }
        }.tint(Atlas.gold)
    }
}

struct FridayLaunchSettings:View {
    @AppStorage("friday.shortcut.private") private var permission = false
    @AppStorage("compass.friday.repeat") private var handsFree = false
    @AppStorage("compass.friday.review") private var review = false
    var body:some View {
        Form {
            Section("Start a conversation") {
                Text("Say “Siri, start Friday in Compass.” Unlock if asked, then wait for the microphone. Allow Speech Recognition and Microphone in Settings the first time.")
                Toggle("Listen again after each reply",isOn:$handsFree).disabled(review)
                if review { Text("Review dictation is on. Turn it off in Assistant settings to continue hands-free.") }
                Text("Say “stop listening” to finish. Compass stops recording when you leave the app.")
            }
            Section("Without opening the app") {
                Toggle("Allow authenticated quick requests",isOn:$permission)
                Text("This lets Shortcuts access Compass records after iPhone authentication while Compass is closed. Siri may speak personal information aloud. Saving a task needs confirmation.")
                Text("In Shortcuts create a shortcut with the Friday quick request action. Set Request to Ask Each Time. Name it “Friday quick” and say “Siri, Friday quick”. Try “next task”, “show my habits” or “add task Call Sam tomorrow at noon”.")
                Text("For general questions on supported devices use Continue Friday on device. That shortcut uses Apple Intelligence without reading your records.")
            }
            Section("Use a custom phrase or button") {
                Text("In iPhone Settings → Accessibility → Vocal Shortcuts, choose a Siri request or your saved shortcut. Train a distinct phrase such as “Hello Friday”. You can also assign the shortcut in Settings → Action Button.")
                Text("iOS listens for a configured phrase. Compass does not run a permanent microphone or background service.")
            }
        }.navigationTitle("Start Friday")
    }
}
