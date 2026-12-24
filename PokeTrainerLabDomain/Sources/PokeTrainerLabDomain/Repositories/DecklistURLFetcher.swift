import Foundation

public enum DecklistURLFetchError: Error, Sendable, Equatable {
    case invalidURL
    case unsupportedScheme
    case httpStatus(Int)
    case responseTooLarge
    case unsupportedContentType(String?)
    case network(String)
}

/// Fetches the text behind a user-pasted decklist URL. Implementations must
/// enforce HTTPS, a size cap and a timeout; extraction/parsing stay in use
/// cases so failures can be reported honestly per step.
public protocol DecklistURLFetcher: Sendable {
    func fetchText(from url: URL) async throws -> String
}
