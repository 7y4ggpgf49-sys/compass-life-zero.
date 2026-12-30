import CryptoKit
import SwiftUI

struct GoogleConsentView: View {
    let service: String
    @EnvironmentObject private var api: CompassBackend
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var connection: Connection?
    @State private var pending = ""
    @State private var write = false
    @State private var review: Review?
    @State private var busy = false
    @State private var removing = false
    @State private var message = ""
    private struct Connection: Decodable {
        let ready, managed, canWrite, write: Bool
        let email: String?
    }
    private struct Start: Decodable { let request: String; let url: URL }
    private struct Review: Decodable { let stage: String; let email: String?; let write: Bool }
    private struct Receipt: Decodable { let linked, closed: Bool? }
    private var key: String { "compass.pending.google." + service + "." + api.baseURL }
    private var requestURL:URL {
        let digest = SHA256.hash(data:Data(key.utf8)).map { String(format:"%02x",$0) }.joined()
        return DeviceEnvelope.file("google-request-"+digest)
    }
    private var title: String { service == "gmail" ? "Gmail" : "Google Calendar" }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
            ProgressView(value:connection?.email != nil ? 3.0 : (pending.isEmpty ? 1.0 : 2.0),total:3).accessibilityLabel("Connection steps")
            VStack(alignment:.leading,spacing:8) {
                Label("1 · Private server",systemImage:"server.rack").font(.headline)
                Text(api.baseURL)
                Text("Google handles sign-in. Compass keeps the approved connection on your private server. Grant only the access you need.")
                Button("Check connection") { perform("connection") }.buttonStyle(.bordered)
            }.padding().compassCard()
            Label("2 · Google access",systemImage:"person.badge.key").font(.headline)
            if let connection {
                if let email = connection.email {
                    Text(email)
                    Text(connection.write ? "Read and write access" : "Read only")
                    Button("Remove server link",role:.destructive) { removing = true }
                } else if connection.managed {
                    Text("This connection is managed through server credentials.")
                } else if !connection.ready {
                    Text("The server needs Google consent enabled and OAuth credentials configured.")
                } else if pending.isEmpty {
                    if connection.canWrite {
                        Toggle(service == "gmail" ? "Also allow sending" : "Also allow event changes",isOn:$write)
                    }
                    Button("Continue to Google for " + title) { perform("start") }
                } else {
                    Text("Finish in Google and return within ten minutes to review the account.")
                    Button("Review Google response") { perform("review") }
                    if let review, let email = review.email, review.stage == "review" {
                        Label("3 · Review " + email,systemImage:"checkmark.shield").font(.headline)
                        Text(review.write ? "Read and write access" : "Read only")
                        Button("Link reviewed account") { perform("approve") }
                    }
                    Button("Cancel sign-in",role:.destructive) { perform("cancel") }
                }
            }
            if busy { ProgressView() }
            Text(message)
            Link("Manage or revoke access at Google",destination:URL(string:"https://myaccount.google.com/connections")!)
        }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("GoogleConsentView").navigationTitle(title).disabled(busy)
        .task(id:key) {
            connection = nil
            review = nil
            pending = ""
            do {
                if let saved = try DeviceEnvelope.load(String.self,from:requestURL) {
                    pending = saved
                } else if let old = UserDefaults.standard.string(forKey:key), !old.isEmpty {
                    try remember(old)
                }
                perform("connection")
            } catch { message = "Cannot read pending authorization. Unlock your phone and reopen Google consent." }
        }
        .onChange(of:phase) { _,value in if value == .active && !pending.isEmpty { perform("review") } }
        .confirmationDialog("Remove the stored link? Revoke Google permissions separately in your Google account.",isPresented:$removing,titleVisibility:.visible) {
            Button("Remove link",role:.destructive) { perform("disconnect") }
        }
    }
    private func remember(_ request:String) throws {
        if request.isEmpty { try DeviceEnvelope.remove(requestURL) }
        else { try DeviceEnvelope.save(request,to:requestURL) }
        UserDefaults.standard.removeObject(forKey:key)
        pending = request
        review = nil
    }
    private func perform(_ operation:String) {
        guard !busy else { return }
        busy = true; message = ""
        let origin = key
        Task {
            defer { busy = false }
            var body:[String:Any] = ["service":service,"request":pending]
            let path = "/google/" + operation
            do {
                guard origin == key else { return }
                switch operation {
                case "start":
                    body["write"] = write; body["confirm"] = "AUTHORIZE GOOGLE"
                    let result: Start = try await api.post(path,body:body)
                    guard result.url.scheme == "https", result.url.host == "accounts.google.com",
                          result.url.path == "/o/oauth2/v2/auth", result.url.user == nil, result.url.password == nil,
                          result.url.port == nil else { throw URLError(.badURL) }
                    try remember(result.request)
                    openURL(result.url)
                    return
                case "review":
                    let result: Review = try await api.post(path,body:body)
                    review = result
                    message = result.stage == "failed" ? "Sign-in failed. Cancel and try again." : result.stage
                    return
                case "approve","disconnect","cancel":
                    if operation == "approve" { body["email"] = review?.email; body["confirm"] = "LINK REVIEWED ACCOUNT" }
                    if operation == "disconnect" { body["email"] = connection?.email; body["confirm"] = "REMOVE GOOGLE LINK" }
                    let receipt: Receipt = try await api.post(path,body:body)
                    guard receipt.linked == true || receipt.closed == true else { throw URLError(.badServerResponse) }
                    if operation != "cancel" {
                        let engine = ConnectionEngine.shared
                        engine.load(api)
                        let probe:AccessProbe = service == "gmail" ? .gmail : .calendar
                        let result = operation == "disconnect" ? "Grant removed. Reconnect to check access." : "Link changed. Retest Google read access."
                        engine.record(probe,result:.unverified(result),detail:"",status:nil,api:api)
                    }
                    try remember(""); connection = nil; write = false
                default: break
                }
                connection = try await api.post("/google/connection",body:["service":service])
                if connection?.email != nil { try remember("") }
            } catch {
                if (error as NSError).code == 410 { try? remember("") }
                message = error.localizedDescription
            }
        }
    }
}
