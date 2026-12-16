import Foundation
import PokeTrainerLabDomain

/// HTTPS-only, size-capped decklist URL fetcher. Redirects are followed by
/// URLSession; the final response is still validated for status, size and
/// a text-like content type before any parsing happens.
public struct URLSessionDecklistFetcher: DecklistURLFetcher {
    public static let maximumBytes = 512 * 1024

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchText(from url: URL) async throws -> String {
        guard url.scheme?.lowercased() == "https" else {
            throw DecklistURLFetchError.unsupportedScheme
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("text/plain, text/html;q=0.9", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw DecklistURLFetchError.network(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, !(200 ..< 300).contains(http.statusCode) {
            throw DecklistURLFetchError.httpStatus(http.statusCode)
        }
        guard data.count <= Self.maximumBytes else {
            throw DecklistURLFetchError.responseTooLarge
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
