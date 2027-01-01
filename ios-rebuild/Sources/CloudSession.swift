import Foundation

struct CloudSession: Codable {
    let origin: String
    let account: UUID
    let email: String
    let access: String
    let refresh: String
    let expiry: Date

    func valid(for server: String, account expected: UUID? = nil) -> Bool {
        origin == server && (expected == nil || expected == account) && !access.isEmpty && !refresh.isEmpty
    }

    func needsRefresh(at date: Date = Date()) -> Bool {
        expiry.timeIntervalSince(date) <= 90
    }

    static func revoked(_ status: Int, code: String?) -> Bool {
        status == 401 || (status == 400 && ["invalid_grant","refresh_token_not_found","refresh_token_already_used","session_not_found","session_expired","user_not_found"].contains(code ?? ""))
    }
}

#if canImport(Security)
import Security

enum CloudSessionStore {
    private static var query: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"com.compasslifezero.cloud.session.v1",
         kSecAttrAccount as String:"current"]
    }

    static func read() throws -> CloudSession? {
        var search = query
        search[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(search as CFDictionary,&item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else {
            throw NSError(domain:NSOSStatusErrorDomain,code:Int(status))
        }
        return try JSONDecoder().decode(CloudSession.self,from:data)
    }

    static func write(_ value: CloudSession?) throws {
        var status: OSStatus
        if let value {
            let attributes: [String:Any] = [
                kSecValueData as String:try JSONEncoder().encode(value),
                kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            ]
            status = SecItemUpdate(query as CFDictionary,attributes as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(query.merging(attributes) { _,new in new } as CFDictionary,nil)
            }
        } else {
            status = SecItemDelete(query as CFDictionary)
            if status == errSecItemNotFound { return }
        }
        guard status == errSecSuccess else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(status)) }
    }
}
#endif
