import Foundation

public struct CardSourceMetadata: Sendable, Hashable, Codable {
    public let provider: CardSourceProvider
    public let rawTags: [String]
    public let rawSubtype: String?

    public init(provider: CardSourceProvider, rawTags: [String] = [], rawSubtype: String? = nil) {
        self.provider = provider
        self.rawTags = rawTags
        self.rawSubtype = rawSubtype
    }
}

public enum CardSourceProvider: String, Sendable, Hashable, Codable, CaseIterable {
    case malie
    case tcgDex
}
