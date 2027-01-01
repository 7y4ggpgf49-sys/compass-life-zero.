import Foundation
import Security

/// This-device-only capture queue. One protected item per capture keeps drafts
/// out of preferences and avoids rewriting unrelated entries after a failure.
struct WatchOutbox: Codable, Identifiable {
    let id:UUID
    let kind:String
    let note:String
    let amount:Int
    let sent:Date
    var attempts = 0
    var nextAttempt = Date.distantPast
    var expired:Bool { Date().timeIntervalSince(sent) >= 7*86400 }
    private static let key:[String:Any] = [
        kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"com.compasslifezero.watch.capture.v1"
    ]
    private var identity:[String:Any] {
        var attrs = Self.key
        attrs[kSecAttrAccount as String] = id.uuidString
        return attrs
    }
    static func load() throws -> [Self] {
        var query = key
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitAll
        var result:CFTypeRef?
        let code = SecItemCopyMatching(query as CFDictionary,&result)
        if code == errSecItemNotFound { return [] }
        guard code == errSecSuccess,let records = result as? [[String:Any]] else { throw CocoaError(.fileReadNoPermission) }
        // Generic passwords must be read one at a time, not with a bulk data query.
        var entries = [Self]()
        for row in records {
            guard let keyID = row[kSecAttrAccount as String] as? String else { throw CocoaError(.fileReadCorruptFile) }
            var lookup = key
            lookup[kSecAttrAccount as String] = keyID
            lookup[kSecReturnData as String] = true
            var raw:CFTypeRef?
            guard SecItemCopyMatching(lookup as CFDictionary,&raw) == errSecSuccess,let data = raw as? Data else { throw CocoaError(.fileReadNoPermission) }
            let item = try JSONDecoder().decode(Self.self,from:data)
            guard item.id.uuidString == keyID,(0...5).contains(item.attempts) else { throw CocoaError(.fileReadCorruptFile) }
            entries.append(item)
        }
        return entries.sorted { $0.sent < $1.sent }
    }
    func save() throws {
        let bytes = try JSONEncoder().encode(self)
        var attrs = identity
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        attrs[kSecValueData as String] = bytes
        var result = SecItemAdd(attrs as CFDictionary,nil)
        if result == errSecDuplicateItem {
            result = SecItemUpdate(identity as CFDictionary,[kSecValueData as String:bytes] as CFDictionary)
        }
        guard result == errSecSuccess else { throw CocoaError(.fileWriteUnknown) }
    }
    func remove() throws {
        let result = SecItemDelete(identity as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw CocoaError(.fileWriteUnknown) }
    }
}
