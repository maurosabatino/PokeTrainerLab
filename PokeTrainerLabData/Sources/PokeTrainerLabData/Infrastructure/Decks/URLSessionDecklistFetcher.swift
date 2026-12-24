import Foundation
import PokeTrainerLabDomain

/// HTTPS-only, size-capped decklist URL fetcher.
///
/// Security shape (see `DecklistURLPolicy` and the security audit doc):
/// - initial URL and every redirect target pass the SSRF policy before
///   the request is made (redirect delegate in `BoundedHTTPDownload`),
///   not after; cross-host HTTPS redirects stay allowed (shorteners,
///   CDNs) because no credential header rides along;
/// - the body is streamed and aborted as soon as it exceeds the cap, so
///   a hostile server cannot exhaust memory with an unbounded response
///   (the previous `data(for:)` checked size only after downloading);
/// - the session is ephemeral (no cookies/cache from a user-pasted URL
///   persist or leak into later requests) with request+resource
///   timeouts;
/// - final status and a text-like content type are validated before any
///   parsing happens.
public struct URLSessionDecklistFetcher: DecklistURLFetcher {
    public static let maximumBytes = 512 * 1024

    private let session: URLSession

    public init(session: URLSession? = nil) {
        self.session = session ?? BoundedHTTPDownload.ephemeralSession(
            timeoutForRequest: 20,
            timeoutForResource: 30
        )
    }

    public func fetchText(from url: URL) async throws -> String {
        try DecklistURLPolicy.validate(url)
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("text/plain, text/html;q=0.9", forHTTPHeaderField: "Accept")
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await BoundedHTTPDownload.data(
                session: session,
                request: request,
                maximumBytes: Self.maximumBytes,
                redirectPolicy: .decklist
            )
        } catch BoundedHTTPDownloadError.responseTooLarge {
            throw DecklistURLFetchError.responseTooLarge
        } catch is BoundedHTTPDownloadError {
            throw DecklistURLFetchError.unsupportedContentType(nil)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DecklistURLFetchError.network(error.localizedDescription)
        }
        if !(200 ..< 300).contains(response.statusCode) {
            throw DecklistURLFetchError.httpStatus(response.statusCode)
        }
        let contentType = response.mimeType?.lowercased()
        let textTypes = ["text/plain", "text/html", "application/json", "text/markdown"]
        guard let contentType, textTypes.contains(contentType) else {
            throw DecklistURLFetchError.unsupportedContentType(contentType)
        }
        guard let text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1) else {
            throw DecklistURLFetchError.unsupportedContentType(contentType)
        }
        return text
    }
}
