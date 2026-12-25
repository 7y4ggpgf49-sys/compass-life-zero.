import Foundation
import Security
import SwiftUI

private enum CompassBankCredentialStore {
    private static let service = "com.compasslifezero.nativev2.bank"
    private static let account = "backend-owner-token"
    static func read() throws -> String {
        let query: [String: Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account,kSecAttrSynchronizable as String:kCFBooleanFalse as Any,kSecReturnData as String:true,kSecMatchLimit as String:kSecMatchLimitOne]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data, let value = String(data:data,encoding:.utf8), !value.isEmpty else { throw CompassIntegrationError.invalidConfiguration }
        return value
    }
    static func save(_ value:String) throws {
        let data=Data(value.utf8)
        let query:[String:Any]=[
            kSecClass as String:kSecClassGenericPassword,
            kSecAttrService as String:service,
            kSecAttrAccount as String:account,
            kSecAttrSynchronizable as String:kCFBooleanFalse as Any
        ]
        let attributes:[String:Any]=[
            kSecValueData as String:data,
            kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status=SecItemUpdate(query as CFDictionary,attributes as CFDictionary)
        if status == errSecItemNotFound {
            var item=query
            item.merge(attributes) { _, new in new }
            guard SecItemAdd(item as CFDictionary,nil)==errSecSuccess else { throw CompassIntegrationError.invalidConfiguration }
        } else if status != errSecSuccess { throw CompassIntegrationError.invalidConfiguration }
    }
    static func clear() {
        SecItemDelete([kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account,kSecAttrSynchronizable as String:kCFBooleanFalse as Any] as CFDictionary)
    }
    static var isConfigured:Bool { (try? read()) != nil }
}

@MainActor
struct CompassBankConnectionSetupView: View {
    @State private var ownerToken=""
    @State private var isConfigured=CompassBankCredentialStore.isConfigured
    @State private var errorMessage:String?
    @State private var showToken=false
    private let backendURL=URL(string:"https://compass-api-production-2ac7877e.up.railway.app")!
    private var backend:CompassPlaidAPIClient {
        CompassPlaidAPIClient(baseURL:backendURL) { try CompassBankCredentialStore.read() }
    }
    var body:some View {
        Form {
            Section("Secure backend access") {
                Text("Enter the Railway OWNER_TOKEN. Compass stores this token in the iPhone Keychain, not in app preferences or source code.")
                    .font(.footnote).foregroundStyle(.secondary)
                Group {
                    if showToken { TextField("Railway OWNER_TOKEN",text:$ownerToken) }
                    else { SecureField("Railway OWNER_TOKEN",text:$ownerToken) }
                }
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                Toggle("Show token while entering",isOn:$showToken)
                Button("Save secure backend access") {
                    do {
                        let clean=ownerToken.trimmingCharacters(in:.whitespacesAndNewlines)
                        guard clean.count >= 40 && clean.count <= 512 else { throw CompassIntegrationError.invalidConfiguration }
                        try CompassBankCredentialStore.save(clean)
                        ownerToken=""
                        isConfigured=true
                        errorMessage=nil
                    } catch { errorMessage="Token was not saved. Check the Railway OWNER_TOKEN and try again." }
                }
                .disabled(ownerToken.trimmingCharacters(in:.whitespacesAndNewlines).count < 40)
                if isConfigured { Label("Backend token stored in Keychain",systemImage:"checkmark.shield.fill").foregroundStyle(.green) }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                Button("Remove saved backend token",role:.destructive) {
                    CompassBankCredentialStore.clear()
                    isConfigured=false
                }.disabled(!isConfigured)
            }
            Section("Connect Chime") {
                if isConfigured {
                    NavigationLink { CompassPlaidBankConnectionView(backend:backend) } label: {
                        Label("Open secure bank connection",systemImage:"building.columns")
                    }
                } else {
                    Text("Save the backend token first to enable bank connection.").foregroundStyle(.secondary)
                }
                Text("Plaid credentials and permanent bank access tokens stay on Railway. Compass uses Plaid Link for the bank authorization flow.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Bank Connections")
    }
}
