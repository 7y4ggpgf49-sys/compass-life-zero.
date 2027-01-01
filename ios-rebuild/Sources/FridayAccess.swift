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
    @AppStorage("compass.device.days") private var days = 0
    @State private var record = RememberedDevice.current
    @State private var status = ""
    @State private var busy = false
    var body:some View {
        Group {
            if let record {
                LabeledContent(record.label,value:record.until == .distantFuture ? "Until forgotten" : record.until.formatted(date:.abbreviated,time:.omitted))
                Button("Forget this device",role:.destructive) {
                    do {
                        try DeviceEnvelope.remove(RememberedDevice.url)
                        self.record = nil
                        status = "Automatic unlock prompts disabled."
                    } catch { status = error.localizedDescription }
                }
            }
            Group {
                Picker("Remember for",selection:$days) {
                    Text("Until I forget this device").tag(0)
                    ForEach([1,7,30,90],id:\.self) { Text("\($0) days").tag($0) }
                }
                Button(record == nil ? "Remember this device" : "Update remembered duration") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            let context = LAContext()
                            guard try await context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Remember this device for automatic unlock prompts") else { return }
                            let value = RememberedDevice.Registration(label:UIDevice.current.model,until:days == 0 ? .distantFuture : Date().addingTimeInterval(Double(days)*86400))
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
    @Binding var tab:Int
    @AppStorage("friday.archive") private var archive = false
    @State private var previous = 0
    @ObservedObject private var area = FridayLocation.shared
    @ObservedObject private var inbox = FridayShortcutInbox.shared
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var owner:LivingFriday
    private var page:String {
        switch tab {
        case 1: return area.area ?? "Life"
        case 2: return "Assistant"
        case 3: return "Missions"
        case 4: return area.area ?? "Search"
        default: return "Home"
        }
    }
    func body(content:Content) -> some View {
        #if DEBUG && targetEnvironment(simulator) && PERSONAL_BUILD
        let _ = FrameProbe.navigation?.evaluated("access")
        #endif
        content.modifier(OrbitHost(owner:owner))
            .onChange(of:tab,initial:true) { old,new in
                if new == 2 {
                    if old != 2 { previous = old }
                    if !owner.keyboardReply && !owner.text.isEmpty { owner.text = "" }
                } else { owner.origin = nil }
                owner.expanded = new == 2
            }
            .onChange(of:archive) { _,enabled in
                owner.archiveChanged(enabled)
            }
            .onChange(of:page,initial:true) { _,name in owner.area = name; Stability.shared.mark(.navigation,page:name) }
            .onChange(of:owner.openRequest) { _,_ in
                if tab != 2 {
                    owner.origin = owner.context
                    tab = 2
                }
            }
            .onChange(of:owner.backRequest) { _,_ in
                if tab == 2 { tab = previous }
            }
            .onChange(of:inbox.version) { _,_ in owner.open() }
            .onChange(of:phase,initial:true) { _,p in owner.phase = p }
    }
}

struct FridayLaunchSettings:View {
    @AppStorage("friday.shortcut.private") private var permission = false
    @AppStorage("compass.friday.repeat") private var handsFree = false
    @AppStorage("compass.friday.review") private var review = false
    var body:some View {
        CompassForm("FridayLaunchSettings",["Start a conversation", "Without opening the app", "Use a custom phrase or button"]) {
            HStack {
                Image(systemName:"mic.circle").font(.largeTitle)
                VStack(alignment:.leading) {
                    Text(permission ? "Authenticated shortcuts enabled" : "Quick requests off").font(.headline)
                    Text(review ? "Review dictation" : (handsFree ? "Continue after replies" : "One turn at a time"))
                }
            }.padding().compassCard()
            Section("Start a conversation") {
                Text("Say “Siri, start Friday in Compass.” Unlock if asked, then wait for the microphone. Allow Speech Recognition and Microphone in Settings the first time.")
                Toggle("Listen again after each reply",isOn:$handsFree).disabled(review)
                if review { Text("Review dictation is on. Turn it off in Assistant settings to continue hands-free.") }
                Text("Say “stop listening” to finish. Compass stops recording when you leave the app.")
            }.id("Start a conversation")
            Section("Without opening the app") {
                Toggle("Allow authenticated quick requests",isOn:$permission)
                Text("This lets Shortcuts access Compass records after iPhone authentication while Compass is closed. Siri may speak personal information aloud. Saving a task needs confirmation.")
                Text("In Shortcuts create a shortcut with the Friday quick request action. Set Request to Ask Each Time. Name it “Friday quick” and say “Siri, Friday quick”. Try “next task”, “show my habits” or “add task Call Sam tomorrow at noon”.")
                Text("For general questions on supported devices use Continue Friday on device. That shortcut uses Apple Intelligence without reading your records.")
            }.id("Without opening the app")
            Section("Use a custom phrase or button") {
                Text("In iPhone Settings → Accessibility → Vocal Shortcuts, choose a Siri request or your saved shortcut. Train a distinct phrase such as “Hello Friday”. You can also assign the shortcut in Settings → Action Button.")
                Text("iOS listens for a configured phrase. Compass does not run a permanent microphone or background service.")
            }.id("Use a custom phrase or button")
        }.pageIdentity("FridayLaunchSettings").navigationTitle("Start Friday")
    }
}
