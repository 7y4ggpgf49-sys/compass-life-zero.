import Foundation

struct CompassResearchPage {
    let url: URL
    let title: String
    let description: String
    let excerpt: String
}

private final class CompassResearchRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum CompassResearchFetcher {
    enum FetchError: Error {
        case invalidAddress
        case blockedAddress
        case invalidResponse
        case unsupportedContent
        case responseTooLarge
        case unreadablePage
    }

    static func fetch(_ rawAddress: String) async throws -> CompassResearchPage {
        guard rawAddress.count <= 2048,
              let url = validatedURL(rawAddress) else { throw FetchError.invalidAddress }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.timeoutInterval = 15
        request.httpMethod = "GET"
        request.setValue("text/html, text/plain;q=0.9, application/xhtml+xml;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("CompassNativeResearch/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpMaximumConnectionsPerHost = 2
        let session = URLSession(configuration: configuration, delegate: CompassResearchRedirectGuard(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let finalURL = response.url,
              validatedURL(finalURL.absoluteString) != nil else {
            throw FetchError.invalidResponse
        }
        if let length = http.value(forHTTPHeaderField: "Content-Length").flatMap(Int.init),
           length > 1_500_000 {
            throw FetchError.responseTooLarge
        }
        guard data.count <= 1_500_000 else { throw FetchError.responseTooLarge }
        let mime = (http.mimeType ?? "").lowercased()
        guard ["text/html", "text/plain", "application/xhtml+xml"].contains(mime) else {
            throw FetchError.unsupportedContent
        }
        guard let raw = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw FetchError.unreadablePage
        }

        let isHTML = mime != "text/plain"
        let pageTitle = isHTML ? capture(#"<title[^>]*>(.*?)</title>"#, in: raw) : ""
        let metaDescription = isHTML
            ? capture(#"<meta[^>]+name\s*=\s*["']description["'][^>]+content\s*=\s*["'](.*?)["'][^>]*>"#, in: raw)
            : ""
        let cleaned = isHTML ? plainText(from: raw) : raw
        let excerpt = cleaned
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !excerpt.isEmpty else { throw FetchError.unreadablePage }

        let fallback = finalURL.host ?? "Saved web page"
        let decodedTitle = decodeEntities(pageTitle).trimmingCharacters(in: .whitespacesAndNewlines)
        return CompassResearchPage(
            url: finalURL,
            title: decodedTitle.isEmpty ? fallback : String(decodedTitle.prefix(180)),
            description: String(decodeEntities(metaDescription).prefix(500)),
            excerpt: String(decodeEntities(excerpt).prefix(8000))
        )
    }

    private static func validatedURL(_ raw: String) -> URL? {
        guard let parts = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil,
              (parts.query?.count ?? 0) <= 2048,
              parts.port == nil || parts.port == 443,
              let host = parts.host?.lowercased(),
              host.count <= 253,
              host.contains("."),
              !host.hasSuffix("."),
              !host.hasSuffix(".local"),
              !host.hasSuffix(".internal"),
              host != "localhost",
              !host.contains(":"),
              !host.contains("%"),
              !isNumericAddress(host),
              !isNonPublicIPv4(host),
              let url = parts.url else { return nil }
        return url
    }

    private static func isNumericAddress(_ host: String) -> Bool {
        host.split(separator: ".").allSatisfy { piece in
            !piece.isEmpty && piece.allSatisfy(\.isNumber)
        }
    }

    private static func isNonPublicIPv4(_ host: String) -> Bool {
        let pieces = host.split(separator: ".")
        guard pieces.count == 4,
              let first = Int(pieces[0]), let second = Int(pieces[1]),
              let third = Int(pieces[2]), let fourth = Int(pieces[3]),
              pieces.allSatisfy({ Int($0).map { (0...255).contains($0) } ?? false }) else { return false }

        if first == 0 || first == 10 || first == 127 || first >= 224 { return true }
        if first == 172 && (16...31).contains(second) { return true }
        if first == 169 && second == 254 { return true }
        if first == 100 && (64...127).contains(second) { return true }
        if first == 192 && second == 168 { return true }
        if first == 192 && second == 0 && (third == 0 || third == 2) { return true }
        if first == 198 && (second == 18 || second == 19) { return true }
        if first == 198 && second == 51 && third == 100 { return true }
        if first == 203 && second == 0 && third == 113 { return true }
        if first == 255 && second == 255 && third == 255 && fourth == 255 { return true }
        return false
    }

    private static func capture(_ pattern: String, in value: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern,
                                                   options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: value) else { return "" }
        return String(value[range])
    }

    private static func plainText(from html: String) -> String {
        var value = html
        for pattern in ["(?is)<script\\b[^>]*>.*?</script>", "(?is)<style\\b[^>]*>.*?</style>",
                        "(?is)<noscript\\b[^>]*>.*?</noscript>", "(?s)<[^>]+>"] {
            value = value.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        return value
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&#39;", with: "'", options: .caseInsensitive)
            .replacingOccurrences(of: "&quot;", with: "\"", options: .caseInsensitive)
            .replacingOccurrences(of: "&lt;", with: "<", options: .caseInsensitive)
            .replacingOccurrences(of: "&gt;", with: ">", options: .caseInsensitive)
            .replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
    }

    private static func decodeEntities(_ value: String) -> String {
        plainText(from: value)
    }
}
