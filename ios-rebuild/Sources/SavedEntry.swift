import SwiftUI

struct SavedEntry: Codable, Equatable {
    var name:String
    var details:String
    var date:Date?
    var category:String?
    var frequency:String?
    var inputs:[String]?
}
struct RememberEntry:ViewModifier {
    let key:String
    let active:Bool
    @Binding var value:SavedEntry
    @State private var loaded = false
    @State private var failed = false
    @Environment(\.scenePhase) private var phase
    private var file:URL { DeviceEnvelope.file("entry-"+key) }
    private func flush() {
        guard active,loaded else { return }
        do {
            if value.name.isEmpty && value.details.isEmpty && (value.inputs ?? []).allSatisfy({ $0.isEmpty }) { try DeviceEnvelope.remove(file) }
            else { try DeviceEnvelope.save(value,to:file) }
            failed = false
        } catch { failed = true }
    }
    func body(content:Content) -> some View {
        content.onAppear {
            guard active,!loaded else { return }
            do {
                if let saved = try DeviceEnvelope.load(SavedEntry.self,from:file) { value = saved }
                loaded = true
            } catch { failed = true }
        }
        .task(id:value) {
            do { try await Task.sleep(for:.milliseconds(400)); flush() } catch {}
        }
        .onChange(of:phase) { _,next in if next != .active { flush() } }
        .onDisappear { flush() }
        .safeAreaInset(edge:.bottom) {
            if failed { Text("Could not load or save this draft.").font(.caption) }
        }
    }
}
