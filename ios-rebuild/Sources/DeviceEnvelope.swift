import Foundation
import CryptoKit
import Security

// Only for local state. Portable recovery exports use a separate, owner-held key.
enum DeviceEnvelope {
    // Legacy migration re-enters save while holding the lock. Serialize both copies as one generation.
    private static let generation = NSRecursiveLock()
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
        guard try Data(contentsOf:url) == data else { throw CocoaError(.fileWriteUnknown) }
        var target = url, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
    }
    static func save<T:Encodable>(_ value:T,to url:URL) throws {
        generation.lock(); defer { generation.unlock() }
        let bytes = try encode(JSONEncoder().encode(value),key:key(create:true),purpose:url.lastPathComponent)
        try commit(bytes,to:url)
    }
    // Authenticate and validate a large immutable snapshot off the UI thread.
    // The caller decides whether this generation still has permission to commit.
    static func prepare<T:Codable & Equatable>(_ value:T,to url:URL) throws -> @Sendable () throws -> Void {
        let secret = try key(create:true)
        let plain = try JSONEncoder().encode(value)
        let bytes = try encode(plain,key:secret,purpose:url.lastPathComponent)
        let verified = try decode(bytes,key:secret,purpose:url.lastPathComponent)
        guard try JSONDecoder().decode(T.self,from:verified) == value else { throw CocoaError(.fileWriteUnknown) }
        return {
            generation.lock();defer { generation.unlock() }
            guard try key(create:false) == secret else { throw CocoaError(.fileWriteNoPermission) }
            try commit(bytes,to:url)
        }
    }
    private static func commit(_ bytes:Data,to url:URL) throws {
        let mirror = url.appendingPathExtension("repair")
        // Invalidate the old generation before updating, so a deleted record cannot
        // reappear through a stale repair copy after an interrupted write.
        if FileManager.default.fileExists(atPath:mirror.path) { try FileManager.default.removeItem(at:mirror) }
        try write(bytes,url)
        try write(bytes,mirror)
    }
    static func load<T:Codable>(_ type:T.Type,from url:URL,legacy:Bool = false) throws -> T? {
        generation.lock(); defer { generation.unlock() }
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
            } else if !backup || (try? Data(contentsOf:mirror)) != bytes {
                // The primary authenticated and decoded successfully. Rebuild a
                // missing or damaged mirror while the latest copy is readable.
                // A failed mirror repair must not make an authenticated primary appear empty.
                do { try write(bytes,mirror) }
                catch { UserDefaults.standard.set(Date(),forKey:"compass.repair.pending") }
            }
            return value
        }
        throw CocoaError(.fileReadCorruptFile)
    }
    /// Unlike load(), inspection never migrates files, creates a key or repairs a copy.
    static func inspectLocalFiles() throws -> (checked:Int,unreadable:Int,mirrorIssues:Int) {
        generation.lock(); defer { generation.unlock() }
        let folder = file("timer").deletingLastPathComponent()
        let fm = FileManager.default
        var files = Set<URL>()
        if fm.fileExists(atPath:folder.path) {
            for path in try fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles) {
                files.insert(path.pathExtension == "repair" ? path.deletingPathExtension() : path)
            }
        }
        for name in ["WatchInbox.json","FocusAlerts-v1.json"] {
            let url = URL.applicationSupportDirectory.appending(path:name)
            if fm.fileExists(atPath:url.path) || fm.fileExists(atPath:url.appendingPathExtension("repair").path) {
                files.insert(url)
            }
        }
        guard !files.isEmpty else { return (0,0,0) }
        let secret = try key(create:false)
        var failed = 0, divergent = 0
        for path in files {
            guard let bytes = try? Data(contentsOf:path),
                  (try? decode(bytes,key:secret,purpose:path.lastPathComponent)) != nil else {
                failed += 1
                continue
            }
            if (try? Data(contentsOf:path.appendingPathExtension("repair"))) != bytes { divergent += 1 }
        }
        return (files.count,failed,divergent)
    }

    static func remove(_ url:URL) throws {
        generation.lock(); defer { generation.unlock() }
        for target in [url.appendingPathExtension("repair"),url] where FileManager.default.fileExists(atPath:target.path) {
            try FileManager.default.removeItem(at:target)
        }
    }
}
