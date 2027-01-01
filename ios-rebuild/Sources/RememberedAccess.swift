import SwiftUI

struct RememberedAccess:View {
    @EnvironmentObject private var backend:CompassBackend
    @AppStorage("cloud.session.saved") private var saved = false
    @AppStorage("cloud.session.disabled") private var disabled = false
    @AppStorage("friday.archive") private var archive = false
    @AppStorage("compass.friday.allowOnlineSpeech") private var online = false
    @AppStorage("friday.grants.v1") private var grants = Data()
    @State private var record = RememberedDevice.current
    @Environment(\.scenePhase) private var phase

    var body:some View {
        CompassList {
            Section("This iPhone") {
                Label(record == nil ? "Manual unlock" : "Automatic unlock prompt",systemImage:"faceid")
                Text("Returning to Compass still requires device authentication. Change the duration in Settings under Privacy.").font(.caption)
                NavigationLink("Apple permissions and diagnostics") { PermissionDesk() }
            }
            Section("Sign-ins") {
                NavigationLink { LiveAccess() } label: {
                    VStack(alignment:.leading,spacing:6) {
                        Label("Live account checks",systemImage:"checkmark.shield").font(.headline)
                        Text("Check the server and provider access without sending a message or changing a record.").font(.footnote).foregroundStyle(.secondary)
                    }.padding().compassCard()
                }
                NavigationLink {
                    CloudDesk()
                } label: {
                    LabeledContent("Compass Cloud",value:disabled ? "Session only" : (saved ? "Saved" : "Sign in"))
                }
                NavigationLink {
                    NativeBackendSettingsScreen()
                } label: {
                    LabeledContent("Private server",value:backend.isConfigured ? "Key stored" : "Connect")
                }
                Text("Stored credentials can expire. Open each service to check access or disconnect.").font(.caption)
                NavigationLink("Google Calendar access") { GoogleConsentView(service:"calendar") }
                NavigationLink("Gmail access") { GoogleConsentView(service:"gmail") }
                NavigationLink("Bank access and cached records") { BankDesk() }
            }
            Section("Friday") {
                LabeledContent("Chats and reply drafts",value:archive ? "Saving" : "Off")
                LabeledContent("Online dictation preference",value:online ? "Allowed" : "Off")
                LabeledContent("Unexpired memory grants",value:String(MemoryAllowance.list(grants).count))
                NavigationLink("Review memory access") { MemoryAccess() }
                NavigationLink("Review action permissions") { FridayAutonomyDesk() }
            }
            Section("Working copies") {
                Text("Unfinished entries and Office working copies are encrypted on this device. Clear a calculator with Clear inputs. Use the trash control in Office to discard both working copies. Save or export files separately before deleting Compass.")
                NavigationLink("Check local storage") { StorageAudit() }
            }
        }
        .onAppear { record = RememberedDevice.current }
        .onChange(of:phase) { _,p in if p == .active { record = RememberedDevice.current } }
        .pageIdentity("RememberedAccess").navigationTitle("Remembered access")
    }
}
