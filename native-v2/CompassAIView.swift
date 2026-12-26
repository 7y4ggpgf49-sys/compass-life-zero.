import SwiftUI
import Foundation
import Security

enum CompassAIKeychain {
    private static let service = "com.compasslifezero.nativev2.ai"

    static func save(_ value: String, account: String = "provider-api-key") throws {
        guard !value.isEmpty, value.count <= 4096 else { throw KeyError.unavailable }
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kCFBooleanFalse as Any
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let result = SecItemAdd(add as CFDictionary, nil)
            guard result == errSecSuccess else { throw KeyError.unavailable }
        } else if update != errSecSuccess {
            throw KeyError.unavailable
        }
    }

    static func load(account: String = "provider-api-key") throws -> String? {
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

    static func delete(account: String = "provider-api-key") throws {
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
    @Published var availableModels: [String] = []
    private var activeSession: URLSession?
    private var requestCancelled = false

    private enum RequestError: Error {
        case invalidResponse
        case httpStatus(Int)
        case emptyResponse
        case responseTooLarge
    }

    func cancel() {
        guard busy else { return }
        requestCancelled = true
        activeSession?.invalidateAndCancel()
        status = "Cancelling request…"
    }

    func send(prompt: String, endpoint: String, model: String,
              fallbackEndpoint: String = "", fallbackModel: String = "") async {
        guard !busy else { return }
        let cleanPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPrompt.isEmpty, cleanPrompt.count <= 12_000 else {
            status = "Enter a prompt under 12,000 characters."
            return
        }
        guard Self.validModel(model), Self.endpointURL(endpoint) != nil else {
            status = "Check the primary HTTPS endpoint and model name."
            return
        }
        do {
            guard let primaryKey = try CompassAIKeychain.load(), !primaryKey.isEmpty else {
                status = "Save the primary provider key in iPhone Keychain first."
                return
            }
            let fallbackURL = Self.endpointURL(fallbackEndpoint)
            let fallbackIsConfigured = fallbackURL != nil && Self.validModel(fallbackModel)
            let fallbackKey = fallbackIsConfigured
                ? try CompassAIKeychain.load(account: "fallback-provider-api-key")
                : nil

            busy = true
            requestCancelled = false
            answer = ""
            usage = "Waiting for provider usage metadata."
            status = "Sending approved prompt…"
            defer {
                busy = false
                activeSession = nil
            }

            do {
                try await performRequest(prompt: cleanPrompt, endpoint: endpoint,
                                         model: model, key: primaryKey)
                status = "Primary provider responded successfully."
            } catch {
                guard !requestCancelled else {
                    status = "Request cancelled."
                    return
                }
                guard let fallbackURL, let fallbackKey, !fallbackKey.isEmpty else {
                    status = Self.failureMessage(error) + " Configure a fallback provider and its separate key to enable automatic failover."
                    return
                }
                status = "Primary provider failed. Trying the configured fallback provider."
                answer = ""
                usage = "Waiting for fallback provider usage metadata."
                do {
                    try await performRequest(prompt: cleanPrompt, endpoint: fallbackEndpoint,
                                             model: fallbackModel, key: fallbackKey)
                    status = "Fallback provider responded successfully."
                } catch {
                    status = requestCancelled
                        ? "Request cancelled."
                        : "Primary and fallback providers both failed. " + Self.failureMessage(error)
                }
            }
        } catch {
            status = "Provider credentials could not be read from Keychain."
        }
    }

    func checkModelAvailability(endpoint: String, model: String) async {
        guard !busy else { return }
        guard Self.validModel(model), let url = Self.modelsURL(endpoint) else {
            status = "Enter a valid HTTPS provider endpoint and model name."
            return
        }
        availableModels = []
        do {
            guard let key = try CompassAIKeychain.load(), !key.isEmpty else {
                status = "Save the provider key before checking model availability."
                return
            }
            busy = true
            defer { busy = false; activeSession = nil }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            let session = URLSession(configuration: configuration,
                                     delegate: CompassAIRequestRedirectGuard(), delegateQueue: nil)
            activeSession = session
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.httpMethod = "GET"
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                status = "Provider returned an invalid model-list response."
                return
            }
            guard (200..<300).contains(http.statusCode) else {
                status = "Model-list check returned HTTP \(http.statusCode). Run the approved connection test if this provider does not expose a model list."
                return
            }
            guard data.count <= 1_000_000 else {
                status = "Provider model list exceeded the 1 MB response limit."
                return
            }
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let rows = object?["data"] as? [[String: Any]] ?? []
            let discovered = Array(Set(rows.compactMap { $0["id"] as? String }.filter { Self.validModel($0) })).sorted()
            availableModels = Array(discovered.prefix(250))
            if let match = rows.first(where: { ($0["id"] as? String) == model }) {
                var details = ["Model is listed by the provider."]
                if let context = match["context_length"] as? Int, context > 0 {
                    details.append("Reported context window: \(context) tokens.")
                }
                let parameters = match["supported_parameters"] as? [String]
                    ?? match["capabilities"] as? [String] ?? []
                let known = parameters.filter { ["tools", "streaming", "vision", "json_mode"].contains($0.lowercased()) }
                if !known.isEmpty {
                    details.append("Provider-reported capabilities: \(known.joined(separator: ", ")).")
                } else {
                    details.append("Provider did not publish capability metadata. Run an approved live test.")
                }
                status = details.joined(separator: " ")
            } else if rows.isEmpty {
                status = "Provider returned no compatible model list. Model availability is unverified."
            } else {
                status = "Model was not found in the provider's model list. Choose a listed model."
            }
        } catch {
            status = "Could not check model availability. Verify the endpoint, key and network."
        }
    }

    private func performRequest(prompt: String, endpoint: String, model: String, key: String) async throws {
        guard let url = Self.endpointURL(endpoint) else { throw RequestError.invalidResponse }
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "messages": [["role": "user", "content": prompt]],
            "stream": true
        ])
        guard let body = request.httpBody, body.count <= 32_000 else {
            throw RequestError.responseTooLarge
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 45
        configuration.timeoutIntervalForResource = 60
        let session = URLSession(configuration: configuration,
                                 delegate: CompassAIRequestRedirectGuard(), delegateQueue: nil)
        activeSession = session
        defer {
            session.invalidateAndCancel()
            if activeSession === session { activeSession = nil }
        }

        let (bytes, response) = try await session.bytes(for: request)
        guard !requestCancelled else { throw CancellationError() }
        guard let http = response as? HTTPURLResponse else { throw RequestError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw RequestError.httpStatus(http.statusCode) }

        var receivedCharacters = 0
        var receivedBytes = 0
        for try await line in bytes.lines {
            guard !requestCancelled else { throw CancellationError() }
            receivedBytes += line.utf8.count
            guard receivedBytes <= 2_000_000 else { throw RequestError.responseTooLarge }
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
                  let token = delta["content"] as? String, !token.isEmpty else { continue }
            let remaining = 20_000 - receivedCharacters
            guard remaining > 0 else { throw RequestError.responseTooLarge }
            let fragment = String(token.prefix(remaining))
            answer += fragment
            receivedCharacters += fragment.count
        }
        guard !requestCancelled else { throw CancellationError() }
        guard !answer.isEmpty else { throw RequestError.emptyResponse }
    }

    private static func validModel(_ value: String) -> Bool {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !clean.isEmpty && clean.count <= 120 &&
            clean.allSatisfy { $0.isLetter || $0.isNumber || "-_./:".contains($0) }
    }

    private static func endpointURL(_ value: String) -> URL? {
        guard let components = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "https",
              CompassNetworkPolicy.isAllowedHTTPSURL(components),
              components.query == nil, components.fragment == nil,
              let url = components.url else { return nil }
        let base = url.absoluteString.hasSuffix("/") ? String(url.absoluteString.dropLast()) : url.absoluteString
        return URL(string: base.hasSuffix("/v1") ? base + "/chat/completions" : base + "/v1/chat/completions")
    }

    private static func modelsURL(_ value: String) -> URL? {
        guard let components = URLComponents(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              CompassNetworkPolicy.isAllowedHTTPSURL(components),
              components.query == nil, components.fragment == nil else { return nil }
        var clean = components
        clean.path = clean.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if clean.path.hasSuffix("/v1") {
            clean.path += "/models"
        } else {
            clean.path += "/v1/models"
        }
        return clean.url
    }

    private static func failureMessage(_ error: Error) -> String {
        if let requestError = error as? RequestError {
            switch requestError {
            case .httpStatus(let code):
                switch code {
                case 401: return "Provider rejected the API key (HTTP 401)."
                case 403: return "Provider denied access (HTTP 403)."
                case 404: return "Endpoint or model was not found (HTTP 404)."
                case 408, 425, 429: return "Provider is temporarily unavailable or rate-limited (HTTP \(code))."
                case 500...599: return "Provider server error (HTTP \(code))."
                default: return "Provider request failed (HTTP \(code))."
                }
            case .invalidResponse: return "Provider returned an invalid response."
            case .emptyResponse: return "Provider returned no readable streaming content."
            case .responseTooLarge: return "Request or response exceeded the configured safety limit."
            }
        }
        return "AI request failed due to a network or provider error."
    }
}

struct CompassAIView: View {
    @AppStorage("compass.native.ai.endpoint") private var endpoint = "https://api.openai.com"
    @AppStorage("compass.native.ai.model") private var model = "gpt-4o-mini"
    @AppStorage("compass.native.ai.fallbackEndpoint") private var fallbackEndpoint = ""
    @AppStorage("compass.native.ai.fallbackModel") private var fallbackModel = ""
    @State private var providerPreset = "OpenAI"
    @StateObject private var client = CompassAIClient()
    @State private var apiKey = ""
    @State private var fallbackAPIKey = ""
    @State private var prompt = ""
    @State private var showingApproval = false
    @State private var pendingAction = "prompt"
    @State private var lastApprovedPrompt = ""
    @State private var keySaved = false

    var body: some View {
        List {
            Section("Primary provider") {
                Picker("Provider preset", selection: $providerPreset) {
                    ForEach(["OpenAI", "OpenRouter", "Groq", "Custom"], id: \.self) { Text($0) }
                }
                Text("Presets fill a suggested HTTPS endpoint and model. Verify the provider's current requirements before sending.")
                    .font(.caption).foregroundStyle(.secondary)
                TextField("HTTPS API base URL", text: $endpoint).textInputAutocapitalization(.never).keyboardType(.URL)
                TextField("Model name", text: $model).textInputAutocapitalization(.never)
                SecureField("Primary API key", text: $apiKey)
                Button("Save primary key to iPhone Keychain") {
                    do {
                        try CompassAIKeychain.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                        apiKey = ""
                        keySaved = true
                        client.status = "Primary API key stored in iOS Keychain."
                    } catch { client.status = "Could not save the primary API key." }
                }.disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Remove primary API key", role: .destructive) {
                    do {
                        try CompassAIKeychain.delete()
                        keySaved = false
                        client.status = "Primary API key removed from Keychain."
                    } catch { client.status = "Could not remove the primary API key." }
                }
                Button("Check model availability") {
                    Task { await client.checkModelAvailability(endpoint: endpoint, model: model) }
                }
                .disabled(client.busy)
                if !client.availableModels.isEmpty {
                    Picker("Provider-listed model", selection: $model) {
                        ForEach(client.availableModels, id: \.self) { item in
                            Text(item).tag(item)
                        }
                    }
                    Text("\(client.availableModels.count) models loaded from the provider. Choose one before approving your next request.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(keySaved ? "A primary key was saved during this session." : "Keys are not displayed after saving.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Automatic fallback provider") {
                TextField("Fallback HTTPS API base URL", text: $fallbackEndpoint)
                    .textInputAutocapitalization(.never).keyboardType(.URL)
                TextField("Fallback model name", text: $fallbackModel)
                    .textInputAutocapitalization(.never)
                SecureField("Fallback provider API key", text: $fallbackAPIKey)
                Button("Save fallback key to iPhone Keychain") {
                    do {
                        try CompassAIKeychain.save(
                            fallbackAPIKey.trimmingCharacters(in: .whitespacesAndNewlines),
                            account: "fallback-provider-api-key"
                        )
                        fallbackAPIKey = ""
                        client.status = "Fallback key stored separately in iOS Keychain."
                    } catch { client.status = "Could not save the fallback key." }
                }.disabled(fallbackAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Remove fallback key", role: .destructive) {
                    do {
                        try CompassAIKeychain.delete(account: "fallback-provider-api-key")
                        client.status = "Fallback key removed from Keychain."
                    } catch { client.status = "Could not remove the fallback key." }
                }
                Text("After a primary request failure, Compass tries this separately configured endpoint and key once. No key is copied between providers.")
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
                }.disabled(client.busy)
                Button("Retry last approved request") {
                    pendingAction = "retry"
                    showingApproval = true
                }.disabled(client.busy || lastApprovedPrompt.isEmpty)
                if client.busy {
                    Button("Cancel request", role: .destructive) { client.cancel() }
                }
            }
            Section("Response") {
                Text(client.status).font(.footnote).foregroundStyle(.secondary)
                Text(client.usage).font(.caption).foregroundStyle(.tertiary)
                if !client.answer.isEmpty { Text(client.answer).textSelection(.enabled) }
            }
            Section("Data handling") {
                Text("Each request sends only the approved prompt to the selected HTTPS endpoint and model. No saved memory, chat history, files, Health data or Money records are attached. Primary and fallback keys remain separate in device-only Keychain storage.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("AI provider")
        .onChange(of: providerPreset) { _, selected in applyProviderPreset(selected) }
        .confirmationDialog("Approve this provider request?", isPresented: $showingApproval, titleVisibility: .visible) {
            if pendingAction == "test" {
                Button("Send minimal test request") {
                    let testPrompt = "Reply with exactly OK."
                    lastApprovedPrompt = testPrompt
                    sendApproved(testPrompt)
                    pendingAction = "prompt"
                }
            } else if pendingAction == "retry" {
                Button("Retry last approved request") {
                    sendApproved(lastApprovedPrompt)
                    pendingAction = "prompt"
                }
            } else {
                Button("Send approved prompt") {
                    let approvedPrompt = prompt
                    lastApprovedPrompt = approvedPrompt
                    sendApproved(approvedPrompt)
                    pendingAction = "prompt"
                }
            }
            Button("Cancel", role: .cancel) { pendingAction = "prompt" }
        } message: {
            Text(pendingAction == "test"
                ? "Send a minimal test prompt to the primary provider. The fallback is attempted only if the primary request fails."
                : (pendingAction == "retry"
                    ? "Resend the last approved prompt to the configured primary and, if needed, fallback provider."
                    : "Only the prompt text will be sent. Provider privacy and retention rules apply."))
        }
    }

    private func sendApproved(_ approvedPrompt: String) {
        Task {
            await client.send(prompt: approvedPrompt, endpoint: endpoint, model: model,
                              fallbackEndpoint: fallbackEndpoint, fallbackModel: fallbackModel)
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
}
