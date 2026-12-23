import Foundation
import PokeTrainerLabDomain

/// Why a bounded download was refused before/without a usable body.
/// Carries no URL or header material, so it is always safe to log/map.
enum BoundedHTTPDownloadError: Error, Equatable, Sendable {
    case responseTooLarge(limitBytes: Int)
    case invalidResponse
    case redirectRejected
}

/// Redirect rules for the bounded download helper.
///
/// `sameHostHTTPS` is for fixed-host API clients (TCGDex/Malie via
/// `HTTPDataClient`, CardTrader, PokéAPI, Limitless, Gemini): a redirect
/// may only stay on the exact original host over HTTPS. This is what
/// keeps credential headers (`Authorization`, `x-goog-api-key`) from
/// being replayed to a different host if an endpoint (or a MITM-able
/// hop) answers 3xx — `URLSession` otherwise follows redirects anywhere
/// and re-sends custom headers.
///
/// `decklist` is for user-pasted decklist URLs, where cross-host HTTPS
/// redirects are legitimate (shorteners, CDNs) but every hop must pass
/// the SSRF policy again.
enum BoundedHTTPRedirectPolicy: Sendable {
    case sameHostHTTPS
    /// Immutable references must resolve directly, without redirection.
    case noRedirectHTTPS
    case decklist

    /// Whether the very first request may be made at all.
    func allowsInitial(_ url: URL) -> Bool {
        switch self {
        case .sameHostHTTPS, .noRedirectHTTPS:
            return Self.isHTTPSHostURL(url)
        case .decklist:
            return (try? DecklistURLPolicy.validate(url)) != nil
        }
    }

    /// Whether a redirect from `original` to `target` may be followed.
    func allowsRedirect(from original: URL?, to target: URL) -> Bool {
        switch self {
        case .noRedirectHTTPS:
            return false
        case .sameHostHTTPS:
            guard let original,
                  Self.isHTTPSHostURL(original),
                  Self.isHTTPSHostURL(target),
                  let originalHost = original.host,
                  let targetHost = target.host
            else { return false }
            return Self.normalizedHost(originalHost) == Self.normalizedHost(targetHost)
        case .decklist:
            return (try? DecklistURLPolicy.validate(target)) != nil
        }
    }

    /// HTTPS, a real host, no embedded credentials, default port only.
    private static func isHTTPSHostURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.user == nil
            && url.password == nil
            && !(url.host ?? "").isEmpty
            && (url.port == nil || url.port == 443)
    }

    /// Host comparison is case-insensitive and ignores one trailing
    /// root dot (`api.example.com.` is the same host, not a new one).
    private static func normalizedHost(_ host: String) -> String {
        var normalized = host.lowercased()
        if normalized.hasSuffix(".") { normalized.removeLast() }
        return normalized
    }
}

/// The one streaming, size-capped download path for
/// `PokeTrainerLabData` network clients.
///
/// - The body is streamed and the download is aborted as soon as it
///   exceeds `maximumBytes` (a declared `Content-Length` over the cap
///   is refused before reading), so a hostile/broken endpoint cannot
///   exhaust memory; the previous `data(for:)` paths checked the size
///   only after the whole body was already in memory.
/// - Redirects are gated by `BoundedHTTPRedirectPolicy` in the task
///   delegate, before the redirected request is made, and capped in
///   count so a redirect loop cannot spin until the resource timeout.
/// - Sessions are ephemeral (no persistent cookies/cache/credentials)
///   with explicit request *and* resource timeouts.
enum BoundedHTTPDownload {
    static let maximumRedirects = 5

    static func ephemeralSession(
        timeoutForRequest: TimeInterval,
        timeoutForResource: TimeInterval
    ) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeoutForRequest
        configuration.timeoutIntervalForResource = timeoutForResource
        configuration.waitsForConnectivity = false
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }

    static func data(
        session: URLSession,
        request: URLRequest,
        maximumBytes: Int,
        redirectPolicy: BoundedHTTPRedirectPolicy
    ) async throws -> (Data, HTTPURLResponse) {
        guard maximumBytes > 0, let url = request.url else {
            throw BoundedHTTPDownloadError.invalidResponse
        }
        guard redirectPolicy.allowsInitial(url) else {
            throw BoundedHTTPDownloadError.redirectRejected
        }
        let delegate = BoundedHTTPRedirectDelegate(policy: redirectPolicy)
        let (bytes, response) = try await session.bytes(for: request, delegate: delegate)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw BoundedHTTPDownloadError.invalidResponse
        }
        if httpResponse.expectedContentLength > Int64(maximumBytes) {
            throw BoundedHTTPDownloadError.responseTooLarge(limitBytes: maximumBytes)
        }
        var data = Data()
        data.reserveCapacity(min(maximumBytes, 64 * 1024))
        // Chunk the byte stream: appending byte-by-byte to `Data` for a
        // multi-MB payload is needlessly slow.
        var chunk: [UInt8] = []
        chunk.reserveCapacity(64 * 1024)
        for try await byte in bytes {
            chunk.append(byte)
            if data.count + chunk.count > maximumBytes {
                throw BoundedHTTPDownloadError.responseTooLarge(limitBytes: maximumBytes)
            }
            if chunk.count == 64 * 1024 {
                data.append(contentsOf: chunk)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        data.append(contentsOf: chunk)
        return (data, httpResponse)
    }
}

/// Per-request redirect gate. A fresh instance per download keeps the
/// redirect counter scoped to that request.
private final class BoundedHTTPRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let policy: BoundedHTTPRedirectPolicy
    private var redirectCount = 0

    init(policy: BoundedHTTPRedirectPolicy) {
        self.policy = policy
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        redirectCount += 1
        guard redirectCount <= BoundedHTTPDownload.maximumRedirects,
              let target = request.url,
              policy.allowsRedirect(from: task.originalRequest?.url, to: target)
        else {
            // Refusing the redirect surfaces the 3xx response itself;
            // callers map non-2xx to their typed errors, and no request
            // (with its credential headers) reaches the other host.
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
