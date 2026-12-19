import Foundation
import PokeTrainerLabDomain

/// HTTPS-only, size-capped decklist URL fetcher.
///
/// Security shape (see `DecklistURLPolicy` and the security audit doc):
/// - initial URL and every redirect target pass the SSRF policy before
///   the request is made (redirect delegate), not after;
/// - the body is streamed and aborted as soon as it exceeds the cap, so
///   a hostile server cannot exhaust memory with an unbounded response
///   (the previous `data(for:)` checked size only after downloading);
/// - final status and a text-like content type are validated before any
///   parsing happens.
public struct URLSessionDecklistFetcher: DecklistURLFetcher {
    public static let maximumBytes = 512 * 1024

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetchText(from url: URL) async throws -> String {
        try DecklistURLPolicy.validate(url)
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue("text/plain, text/html;q=0.9", forHTTPHeaderField: "Accept")
        let data: Data
        let response: URLResponse
        do {
            let (bytes, urlResponse) = try await session.bytes(
                for: request, delegate: RedirectPolicyDelegate()
            )
            response = urlResponse
            if response.expectedContentLength > Int64(Self.maximumBytes) {
                throw DecklistURLFetchError.responseTooLarge
            }
            var collected = Data()
            collected.reserveCapacity(min(Self.maximumBytes, 64 * 1024))
            for try await byte in bytes {
                collected.append(byte)
                if collected.count > Self.maximumBytes {
                    throw DecklistURLFetchError.responseTooLarge
                }
            }
            data = collected
        } catch let error as DecklistURLFetchError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DecklistURLFetchError.network(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, !(200 ..< 300).contains(http.statusCode) {
            throw DecklistURLFetchError.httpStatus(http.statusCode)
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

/// Validates each redirect hop against the same policy as the initial
/// URL; an invalid hop stops the redirect and surfaces as HTTP status.
private final class RedirectPolicyDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let url = request.url, (try? DecklistURLPolicy.validate(url)) != nil else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}
