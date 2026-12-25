import Foundation
import SwiftUI
import LinkKit

/// Server contract for Plaid. Plaid secrets and permanent access tokens stay on the server.
protocol CompassPlaidBackend: Sendable {
    func createLinkToken() async throws -> String
    func exchangePublicToken(_ publicToken: String, institutionName: String?) async throws
}

/// A small URLSession client for the Compass backend. The backend must authenticate the
/// current Compass user and implement these routes; do not point this at Plaid directly.
struct CompassPlaidAPIClient: CompassPlaidBackend {
    let baseURL: URL
    let bearerToken: @Sendable () async throws -> String
    var session: URLSession = .shared

    func createLinkToken() async throws -> String {
        let response: LinkTokenResponse = try await request(path: "/bank/link", method: "POST", body: EmptyBody())
        guard !response.linkToken.isEmpty else { throw CompassIntegrationError.invalidResponse }
        return response.linkToken
    }

    func exchangePublicToken(_ publicToken: String, institutionName: String?) async throws {
        guard !publicToken.isEmpty else { throw CompassIntegrationError.invalidResponse }
        let _: ExchangeResponse = try await request(
            path: "/bank/exchange",
            method: "POST",
            body: ExchangeBody(publicToken: publicToken, institutionName: institutionName)
        )
    }

    private func request<Body: Encodable, Response: Decodable>(
        path: String, method: String, body: Body
    ) async throws -> Response {
        guard baseURL.scheme?.lowercased() == "https",
              let url = URL(string: path, relativeTo: baseURL)?.absoluteURL else {
            throw CompassIntegrationError.invalidConfiguration
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(try await bearerToken())", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        guard data.count <= 256_000,
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw CompassIntegrationError.providerUnavailable
        }
        return try JSONDecoder().decode(Response.self, from: data)
    }

    private struct EmptyBody: Encodable {}
    private struct LinkTokenResponse: Decodable { let linkToken: String; let ticket: String? }
    private struct ExchangeBody: Encodable {
        let publicToken: String
        let institutionName: String?
    }
    private struct ExchangeResponse: Decodable {
        let connected: Bool
    }
}

/// Native Plaid Link screen. The backend owns token creation, token exchange, account
/// storage, transaction sync, webhook verification, and encrypted access-token storage.
@MainActor
struct CompassPlaidBankConnectionView: View {
    let backend: any CompassPlaidBackend

    @State private var linkSession: PlaidLinkSession?
    @State private var isPresentingLink = false
    @State private var isReady = false
    @State private var isLoading = false
    @State private var status = "Connect Chime or another supported bank."
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                Label("Secure bank connection", systemImage: "lock.shield")
                    .font(.headline)
                Text("Compass uses Plaid Link. Your bank login is entered in Plaid's secure flow, not in Compass.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await prepareLink() }
                } label: {
                    HStack {
                        if isLoading { ProgressView() }
                        Text(isLoading ? "Preparing secure connection…" : "Connect bank account")
                    }
                }
                .disabled(isLoading || isPresentingLink)
                .sheet(isPresented: $isPresentingLink) {
                    linkSession?.sheet()
                }
            }
            Section("Connection status") {
                Text(status)
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            Section {
                Text("After linking, Compass will import eligible account balances and transactions through its secure backend. Transaction refresh timing depends on the bank and Plaid.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Bank Connections")
    }

    private func prepareLink() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let token = try await backend.createLinkToken()
            let configuration = LinkTokenConfiguration(
                token: token,
                onSuccess: { success in
                    Task { @MainActor in
                        await finishLink(publicToken: success.publicToken,
                                         institutionName: success.metadata.institution?.name)
                    }
                },
                onExit: { exit in
                    Task { @MainActor in
                        isPresentingLink = false
                        if let error = exit.error {
                            errorMessage = error.displayMessage ?? "Bank connection was cancelled or could not be completed."
                        }
                    }
                },
                onEvent: nil,
                onLoad: {
                    Task { @MainActor in isReady = true }
                }
            )
            linkSession = try Plaid.createPlaidLinkSession(configuration: configuration)
            isReady = true
            isPresentingLink = true
            status = "Choose Chime in Plaid Link to authorize the accounts you want to share."
        } catch {
            errorMessage = "Unable to start bank linking. Check your connection and try again."
            status = "Bank connection not started."
        }
    }

    private func finishLink(publicToken: String, institutionName: String?) async {
        isPresentingLink = false
        isLoading = true
        defer { isLoading = false }
        do {
            try await backend.exchangePublicToken(publicToken, institutionName: institutionName)
            status = "Bank linked. Compass will sync available balances and transactions."
            errorMessage = nil
        } catch {
            status = "Bank authorization completed, but Compass could not finish saving the connection."
            errorMessage = "Try again. The secure backend must complete the token exchange."
        }
    }
}
