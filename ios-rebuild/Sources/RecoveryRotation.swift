import SwiftUI
import SwiftData

@MainActor enum RecoveryRotation {
    static let enabled = "recovery.automatic.enabled"
    static let notice = "recovery.automatic.message"
    private static let last = "recovery.automatic.last"
    private static let folder = URL.applicationSupportDirectory.appending(path:"ProtectedCheckpoints",directoryHint:.isDirectory)
    static func copies() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)) ?? []
        return files.filter { $0.pathExtension == "compass" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    static func check(_ container: ModelContainer, force:Bool = false) {
        let prefs = UserDefaults.standard
        guard UIApplication.shared.isProtectedDataAvailable, force || prefs.bool(forKey:enabled) else { return }
        if !force, let date = prefs.object(forKey:last) as? Date, Date().timeIntervalSince(date) < 21600 { return }
        if !force, let attempt = prefs.object(forKey:last + ".attempt") as? Date,
           Date().timeIntervalSince(attempt) < 900 { return }
        prefs.set(Date(),forKey:last + ".attempt")
        do {
            let data = try LocalSnapshot.export(ModelContext(container))
            let fm = FileManager.default
            try fm.createDirectory(at:folder,withIntermediateDirectories:true)
            let file = folder.appending(path:String(Int(Date().timeIntervalSince1970*1000)) + ".compass")
            try data.write(to:file,options:[.atomic,.completeFileProtection])
            _ = try LocalSnapshot.open(Data(contentsOf:file))
            for old in copies().dropFirst(3) { try fm.removeItem(at:old) }
            prefs.set(Date(),forKey:last)
            prefs.set("Verified " + Date.now.formatted(),forKey:notice)
        } catch {
            prefs.set("Backup interrupted. " + error.localizedDescription,forKey:notice)
        }
    }
    static func newest() throws -> LocalSnapshot {
        for url in copies() {
            if let snapshot = try? LocalSnapshot.open(Data(contentsOf:url)) { return snapshot }
        }
        throw CocoaError(.fileReadCorruptFile)
    }
    static func clear() throws {
        for url in copies() { try FileManager.default.removeItem(at:url) }
        UserDefaults.standard.removeObject(forKey:last)
    }
}

struct RecoveryRotationPanel: View {
    @Environment(\.modelContext) private var db
    @Binding var preview: LocalSnapshot?
    @AppStorage("recovery.automatic.enabled") private var enabled = false
    @AppStorage("recovery.automatic.message") private var notice = ""
    @State private var confirm = false
    var body: some View {
        Section("Protected checkpoints") {
            Toggle("Save encrypted checkpoints",isOn:$enabled)
                .onChange(of:enabled) { _,on in if on { RecoveryRotation.check(db.container,force:true) } }
            Text("Requires your vault key. Keeps the latest three copies on this device, up to one every six hours while open. Copies can retain deleted entries. Export to Files and keep the key separately for a replacement phone.").font(.caption)
            Button("Save checkpoint now") { RecoveryRotation.check(db.container,force:true) }
            Button("Review newest readable copy") {
                preview = nil
                do { preview = try RecoveryRotation.newest(); notice = "Verified. Review the timestamp and contents before adding missing items." }
                catch { notice = "No valid copy for this key. Try importing a saved backup." }
            }
            Button("Delete checkpoints",role:.destructive) { confirm = true }
                .confirmationDialog("Permanently delete local checkpoints and stop rotation?",isPresented:$confirm,titleVisibility:.visible) {
                    Button("Delete local checkpoints",role:.destructive) {
                        do { enabled = false; preview = nil; try RecoveryRotation.clear(); notice = "Removed." }
                        catch { notice = error.localizedDescription }
                    }
                }
            if !notice.isEmpty { Text(notice).font(.footnote) }
        }
    }
}
