import Foundation

enum FridaySpeechTransport {
    // Network and PCM validation stay off the UI actor. No cookies, disk
    // cache, cross-origin credentials, redirects or unbounded audio bodies.
    static func fetch(_ request:URLRequest) async throws -> FridayWaveform {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 10
        config.allowsConstrainedNetworkAccess = false
        let session = URLSession(configuration:config,delegate:BackendRedirectPolicy(),delegateQueue:nil)
        defer { session.invalidateAndCancel() }
        let (bytes,response) = try await session.bytes(for:request)
        let count = response.expectedContentLength
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              response.url == request.url, response.mimeType == FridaySpeechPolicy.media,
              (4800...960000).contains(count), count.isMultiple(of:2) else { throw URLError(.badServerResponse) }
        var pcm = Data(capacity:Int(count))
        for try await byte in bytes {
            if pcm.count.isMultiple(of:4096) { try Task.checkCancellation() }
            guard pcm.count < count else { throw URLError(.dataLengthExceedsMaximum) }
            pcm.append(byte)
        }
        guard pcm.count == count, let stream = FridaySpeechPolicy.waveform(pcm) else {
            throw URLError(.cannotDecodeContentData)
        }
        return stream
    }
}
