import Foundation
import CryptoKit
import Security

// Only for local state. Portable recovery exports use a separate, owner-held key.
enum DeviceEnvelope {
    private static let marker = Data("Compass-device-1\n".utf8)
    private static func key(create:Bool) throws -> SymmetricKey {
        let base:[String:Any] = [
            kSecClass as String:kSecClassGenericPassword,
            kSecAttrService as String:"com.compasslifezero.local.v1",
            kSecAttrAccount as String:"archive-key"
        ]
        var query = base
        query[kSecReturnData as String] = true
        var item:CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary,&item)
        if status == errSecSuccess, let bytes = item as? Data, bytes.count == 32 { return SymmetricKey(data:bytes) }
        guard status == errSecItemNotFound && create else { throw CocoaError(.fileReadNoPermission) }
        let result = SymmetricKey(size:.bits256)
        var values = base
        values[kSecValueData as String] = result.withUnsafeBytes { Data($0) }
        values[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(values as CFDictionary,nil)
        if added == errSecDuplicateItem { return try key(create:false) }
        guard added == errSecSuccess else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(added)) }
        return result
    }
    static func file(_ name:String) -> URL {
        URL.applicationSupportDirectory.appending(path:"LocalPrivate",directoryHint:.isDirectory).appending(path:name)
    }
    static func encode(_ plain:Data, key:SymmetricKey, purpose:String) throws -> Data {
        guard let sealed = try AES.GCM.seal(plain,using:key,authenticating:Data(purpose.utf8)).combined else { throw CocoaError(.fileWriteUnknown) }
        return marker + sealed
    }
    static func decode(_ bytes:Data,key:SymmetricKey,purpose:String) throws -> Data {
        guard bytes.starts(with:marker) else { throw CocoaError(.fileReadCorruptFile) }
        return try AES.GCM.open(AES.GCM.SealedBox(combined:bytes.dropFirst(marker.count)),using:key,authenticating:Data(purpose.utf8))
    }
    private static func write(_ data:Data,_ url:URL) throws {
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try data.write(to:url,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
        var target = url, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
    }
    static func save<T:Encodable>(_ value:T,to url:URL) throws {
        let bytes = try encode(JSONEncoder().encode(value),key:key(create:true),purpose:url.lastPathComponent)
        let mirror = url.appendingPathExtension("repair")
        // Invalidate the old generation before updating, so a deleted record cannot
        // reappear through a stale repair copy after an interrupted write.
        if FileManager.default.fileExists(atPath:mirror.path) { try FileManager.default.removeItem(at:mirror) }
        try write(bytes,url)
        try write(bytes,mirror)
    }
    static func load<T:Codable>(_ type:T.Type,from url:URL,legacy:Bool = false) throws -> T? {
        let fm = FileManager.default
        let mirror = url.appendingPathExtension("repair")
        let primary = fm.fileExists(atPath:url.path)
        let backup = fm.fileExists(atPath:mirror.path)
        guard primary || backup else { return nil }
        if legacy && primary && !backup {
            let raw = try Data(contentsOf:url)
            if !raw.starts(with:marker) {
                let old = try JSONDecoder().decode(type,from:raw)
                try save(old,to:url)
                return old
            }
        }
        let secret = try key(create:false)
        for candidate in [url,mirror] {
            guard let bytes = try? Data(contentsOf:candidate),
                  let plain = try? decode(bytes,key:secret,purpose:url.lastPathComponent),
                  let value = try? JSONDecoder().decode(type,from:plain) else { continue }
            if candidate == mirror {
                try write(bytes,url)
                UserDefaults.standard.set(Date(),forKey:"compass.repair.last")
            } else if !backup { try write(bytes,mirror) }
            return value
        }
        throw CocoaError(.fileReadCorruptFile)
    }
    static func remove(_ url:URL) throws {
        for target in [url.appendingPathExtension("repair"),url] where FileManager.default.fileExists(atPath:target.path) {
            try FileManager.default.removeItem(at:target)
        }
    }
}
