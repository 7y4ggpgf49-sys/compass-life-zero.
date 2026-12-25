import SwiftUI
import Foundation
import Security

enum CompassAIKeychain {
    private static let service = "com.compasslifezero.nativev2.ai"
    private static let account = "provider-api-key"

    static func save(_ value: String) throws {
        guard !value.isEmpty, value.count <= 4096 else { throw KeyError.unavailable }
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let update = SecItemUpdate(query as CFDictionary, updateAttributes as CFDictionary)
        if update == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            add[kSecAttrSynchronizable as String] = kCFBooleanFalse as Any
            let status = SecItemAdd(add as CFDictionary, nil)
            guard status == errSecSuccess else { throw KeyError.unavailable }
        } else if update != errSecSuccess {
            throw KeyError.unavailable
        }
    }

    static func load() throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else { throw KeyError.unavailable }
        return value
    }

    static func delete() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw KeyError.unavailable }
    }

    enum KeyError: Error { case unavailable }
}

struct CompassAIResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable { let content: String? }
        let message: Message
    }
    let choices: [Choice]
}

private final class CompassAIRequestRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class CompassAIClient: ObservableObject {
    @Published var answer = ""
    @Published var status = "No AI provider configured."
    @Published var usage = "Usage not provided by provider."
    @Published var busy = false
    private var activeSession: URLSession?
    private var requestCancelled = false

    func cancel() {
        guard busy else { return }
        requestCancelled = true
        activeSession?.invalidateAndCancel()
        status = "Cancelling request…"
    }

    func send(prompt: String, endpoint: String, model: String) async {
        guard !busy else { return }
        guard prompt.count <= 12000, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            status = "Enter a prompt under 12,000 characters."
            return
        }
        guard endpoint.count <= 512, let url = Self.endpointURL(endpoint) else {
            status = "Enter a valid HTTPS API base URL under 512 characters."
            return
        }
        let cleanModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanModel.isEmpty, cleanModel.count <= 120,
              cleanModel.allSatisfy({ $0.isLetter || $0.isNumber || "-_./:".contains($0) }) else {
            status = "Model name contains unsupported characters or exceeds 120 characters."
            return
        }
        do {
            guard let key = try CompassAIKeychain.load(), !key.isEmpty, key.count <= 4096 else {
                status = "Save a valid API key in provider settings first."
                return
            }
            var request = URLRequest(url: url, timeoutInterval: 45)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": cleanModel,
                "messages": [["role": "user", "content": prompt]],
                "stream": true
            ])
            guard let requestBody = request.httpBody, requestBody.count <= 32_000 else {
                status = "Request is too large. Shorten the prompt."
                return
            }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.timeoutIntervalForRequest = 45
            configuration.timeoutIntervalForResource = 60
            let session = URLSession(configuration: configuration, delegate: CompassAIRequestRedirectGuard(), delegateQueue: nil)
            activeSession = session
            requestCancelled = false
            busy = true
            status = "Sending approved prompt…"
            defer {
                busy = false
                activeSession = nil
                session.invalidateAndCancel()
            }
            answer = ""
            usage = "Waiting for provider usage metadata."
            let (bytes, response) = try await session.bytes(for: request)
            guard !requestCancelled else { return }
            guard let http = response as? HTTPURLResponse else {
                status = "Provider returned an invalid response."
                return
            }
            guard (200..<300).contains(http.statusCode) else {
                status = "Provider request failed with HTTP \(http.statusCode). Check provider settings."
                return
            }
            var receivedCharacters = 0
            var receivedBytes = 0
            for try await line in bytes.lines {
                guard !requestCancelled else { return }
                receivedBytes += line.utf8.count
                guard receivedBytes <= 2_000_000 else {
                    status = "Provider response exceeded the 2 MB streaming limit."
                    break
                }
                guard line.count <= 2_000_000, line.hasPrefix("data:") else { continue }
                let payload = line.dropFirst(5).trimmingCharacters(in: .whitespacesAndNewlines)
                if payload == "[DONE]" { break }
                guard let data = payload.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                if let metadata = object["usage"] as? [String: Any],
                   let promptTokens = metadata["prompt_tokens"] as? Int,
                   let completionTokens = metadata["completion_tokens"] as? Int {
                    let total = metadata["total_tokens"] as? Int ?? promptTokens + completionTokens
                    usage = "Provider-reported tokens: \(promptTokens) prompt, \(completionTokens) completion, \(total) total."
                }
                guard let choices = object["choices"] as? [[String: Any]],
                      let delta = choices.first?["delta"] as? [String: Any],
                      let token = delta["content"] as? String,
                      !token.isEmpty else { continue }
                let remaining = 20_000 - receivedCharacters
                guard remaining > 0 else {
                    status = "Response reached the 20,000 character display limit."
                    break
                }
                let fragment = String(token.prefix(remaining))
                answer += fragment
                receivedCharacters += fragment.count
            }
            guard !requestCancelled else { return }
            guard !answer.isEmpty else {
                status = "Provider returned no readable streaming content."
                return
            }
            status = "Response received. Only the approved prompt was sent."
        } catch {
            if requestCancelled {
                status = "Request cancelled."
            } else {
                status = "AI request failed. Check the connection and provider configuration."
            }
        }
    }

    private func applyProviderPreset(_ selected: String) {
        switch selected {
        case "OpenAI":
            endpoint = "https://api.openai.com"
            model = "gpt-4o-mini"
        case "OpenRouter":
            endpoint = "https://openrouter.ai/api"
            model = "openai/gpt-4o-mini"
        case "Groq":
            endpoint = "https://api.groq.com/openai"
            model = "llama-3.3-70b-versatile"
        default:
            break
        }
        client.status = selected == "Custom"
            ? "Custom provider selected. Enter an HTTPS-compatible endpoint and model."
            : "\(selected) preset loaded. Verify current provider model availability and save its key."
    }
    private static func endpointURL(_ value: String) -> URL? {
        guard let components = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              CompassNetworkPolicy.isAllowedHTTPSURL(components),
              components.query == nil, components.fragment == nil,
              let url = components.url else { return nil }
        let base = url.absoluteString.hasSuffix("/") ? String(url.absoluteString.dropLast()) : url.absoluteString
        return URL(string: base.hasSuffix("/v1") ? base + "/chat/completions" : base + "/v1/chat/completions")
    }
}

struct CompassAIView: View {
    @AppStorage("compass.native.ai.endpoint") private var endpoint = "https://api.openai.com"
    @AppStorage("compass.native.ai.model") private var model = "gpt-4o-mini"
    @State private var providerPreset = "OpenAI"
    @StateObject private var client = CompassAIClient()
    @State private var apiKey = ""
    @State private var prompt = ""
    @State private var showingApproval = false
    @State private var pendingAction = "prompt"
    @State private var lastApprovedPrompt = ""
    @State private var keySaved = false

    var body: some View {
        List {
            Section("Provider") {
                Picker("Provider preset", selection: $providerPreset) {
                    ForEach(["OpenAI", "OpenRouter", "Groq", "Custom"], id: \.self) { Text($0) }
                }
                Text("A preset fills the HTTPS endpoint and suggested model. Confirm the provider's current model and key requirements before sending.")
                    .font(.caption).foregroundStyle(.secondary)
                TextField("HTTPS API base URL", text: $endpoint).textInputAutocapitalization(.never).keyboardType(.URL)
                TextField("Model name", text: $model).textInputAutocapitalization(.never)
                SecureField("API key", text: $apiKey)
                Button("Save API key to iPhone Keychain") {
                    do {
                        try CompassAIKeychain.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                        apiKey = ""
                        keySaved = true
                        client.status = "API key stored in iOS Keychain."
                    } catch {
                        client.status = "Could not save API key to Keychain."
                    }
                }.disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Remove saved API key", role: .destructive) {
                    do {
                        try CompassAIKeychain.delete()
                        keySaved = false
                        client.status = "Saved API key removed from Keychain."
                    } catch { client.status = "Could not remove saved API key." }
                }
                Text(keySaved ? "A key was saved during this session." : "The key is never displayed after saving.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Prompt approval") {
                TextField("Write a prompt", text: $prompt, axis: .vertical).lineLimit(4...10)
                Button("Review prompt before sending") {
                    pendingAction = "prompt"
                    showingApproval = true
                }
                .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || client.busy)
                Button("Test provider connection") {
                    pendingAction = "test"
                    showingApproval = true
                }
                .disabled(client.busy)
                Button("Retry last approved request") {
                    pendingAction = "retry"
                    showingApproval = true
                }
                .disabled(client.busy || lastApprovedPrompt.isEmpty)
            }
            Section("Response") {
                Text(client.status).font(.footnote).foregroundStyle(.secondary)
                Text(client.usage).font(.caption).foregroundStyle(.tertiary)
                if !client.answer.isEmpty { Text(client.answer).textSelection(.enabled) }
            }
            Section("Data handling") {
                Text("Each request sends only the prompt shown above to the HTTPS endpoint and model you selected. No saved memory, chat history, files, Health data or Money records are attached. Provider privacy and retention rules apply. Review the endpoint before saving a key.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("AI provider")
        .onChange(of: providerPreset) { _, selected in
            applyProviderPreset(selected)
        }
        .confirmationDialog("Approve this provider request?", isPresented: $showingApproval, titleVisibility: .visible) {
            if pendingAction == "test" {
                Button("Send minimal test request") {
                    let testPrompt = "Reply with exactly OK."
                    lastApprovedPrompt = testPrompt
                    Task { await client.send(prompt: testPrompt, endpoint: endpoint, model: model) }
                    pendingAction = "prompt"
                }
            } else if pendingAction == "retry" {
                Button("Retry last approved request") {
                    let retryPrompt = lastApprovedPrompt
                    Task { await client.send(prompt: retryPrompt, endpoint: endpoint, model: model) }
                    pendingAction = "prompt"
                }
            } else {
                Button("Send approved prompt") {
                    let approvedPrompt = prompt
                    lastApprovedPrompt = approvedPrompt
                    Task { await client.send(prompt: approvedPrompt, endpoint: endpoint, model: model) }
                    pendingAction = "prompt"
                }
            }
            Button("Cancel", role: .cancel) { pendingAction = "prompt" }
        } message: {
            Text(pendingAction == "test"
                ? "Send a minimal test prompt to the selected HTTPS provider. The provider may charge for usage."
                : (pendingAction == "retry"
                    ? "Resend the last approved prompt to the currently selected provider and model."
                    : "Only the prompt text will be sent over HTTPS. Your other Compass data stays local."))
        }
    }
}
