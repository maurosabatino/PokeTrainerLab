import Foundation

/// Minimal HTTP boundary used by data sources. Decouples concrete sources from
/// `URLSession` so tests can plug an in-memory stub without subclassing.
public protocol HTTPDataClient: Sendable {
    func data(from url: URL) async throws -> Data
}

/// Default `URLSession`-backed client. Configurable timeouts via the initializer
/// for callers that need to tighten or relax network behaviour.
public struct URLSessionHTTPDataClient: HTTPDataClient {
    private let session: URLSession

    /// Catalog payloads (a full set with every card) are the largest
    /// legitimate body; 32 MB is generous and, streamed, stops a
    /// hostile/broken endpoint from exhausting memory.
    public static let maximumResponseBytes = 32 * 1024 * 1024

    public init(timeoutForRequest: TimeInterval = 20, timeoutForResource: TimeInterval = 60) {
        self.session = BoundedHTTPDownload.ephemeralSession(
            timeoutForRequest: timeoutForRequest,
            timeoutForResource: timeoutForResource
        )
    }

    public init(session: URLSession) {
        self.session = session
    }

    public func data(from url: URL) async throws -> Data {
        let data: Data
        let http: HTTPURLResponse
        do {
            (data, http) = try await BoundedHTTPDownload.data(
                session: session,
                request: URLRequest(url: url),
                maximumBytes: Self.maximumResponseBytes,
                redirectPolicy: .sameHostHTTPS
            )
        } catch let error as BoundedHTTPDownloadError {
            // Static detail only: the URL itself never enters an error
            // that may be logged or shown.
            throw CardDataSourceError.malformedResponse(detail: "\(error)")
        }
        guard (200 ..< 300).contains(http.statusCode) else {
            throw CardDataSourceError.httpStatus(
                code: http.statusCode,
                message: HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            )
        }
        return data
    }
}
