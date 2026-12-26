import Foundation

enum CompassNetworkPolicy {
    static func isAllowedPublicHTTPSHost(_ rawHost: String) -> Bool {
        let host = rawHost.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, host.count <= 253, host.contains("."),
              !host.hasSuffix("."), !host.contains(":"), !host.contains("%"),
              host != "localhost", !host.hasSuffix(".localhost"),
              !host.hasSuffix(".local"), !host.hasSuffix(".internal"),
              !host.hasSuffix(".lan"), !host.hasSuffix(".home"),
              !host.hasSuffix(".test"), !host.hasSuffix(".invalid"),
              !host.hasSuffix(".example"), !isNumericAddress(host),
              !isNonPublicIPv4(host) else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        return labels.count >= 2 && labels.allSatisfy { label in
            !label.isEmpty && label.count <= 63 && label.first != "-" && label.last != "-" &&
            label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }

    static func isAllowedHTTPSURL(_ components: URLComponents) -> Bool {
        guard components.scheme?.lowercased() == "https",
              components.user == nil, components.password == nil,
              components.port == nil || components.port == 443,
              let host = components.host else { return false }
        return isAllowedPublicHTTPSHost(host)
    }

    private static func isNumericAddress(_ host: String) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard !labels.isEmpty else { return false }
        return labels.allSatisfy { label in
            if Int(label) != nil { return true }
            let value = label.lowercased()
            return value.hasPrefix("0x") && Int(value.dropFirst(2), radix: 16) != nil
        }
    }

    private static func isNonPublicIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        guard parts.count == 4, let a = Int(parts[0]), let b = Int(parts[1]),
              let c = Int(parts[2]), let d = Int(parts[3]),
              [a,b,c,d].allSatisfy({ (0...255).contains($0) }) else { return false }
        if a == 0 || a == 10 || a == 127 || a >= 224 { return true }
        if a == 172 && (16...31).contains(b) { return true }
        if a == 169 && b == 254 { return true }
        if a == 100 && (64...127).contains(b) { return true }
        if a == 192 && b == 168 { return true }
        if a == 192 && b == 0 && (c == 0 || c == 2) { return true }
        if a == 198 && (b == 18 || b == 19) { return true }
        if a == 198 && b == 51 && c == 100 { return true }
        if a == 203 && b == 0 && c == 113 { return true }
        if a == 255 && b == 255 && c == 255 && d == 255 { return true }
        return false
    }
}
