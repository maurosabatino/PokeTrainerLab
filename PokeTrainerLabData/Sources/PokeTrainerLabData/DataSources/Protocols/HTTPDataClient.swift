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

    public init(timeoutForRequest: TimeInterval = 20, timeoutForResource: TimeInterval = 60) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = timeoutForRequest
        config.timeoutIntervalForResource = timeoutForResource
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
    }

    public init(session: URLSession) {
        self.session = session
    }

    public func data(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse {
            guard (200 ..< 300).contains(http.statusCode) else {
                throw CardDataSourceError.httpStatus(
                    code: http.statusCode,
                    message: HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
                )
            }
        }
        return data
    }
}
