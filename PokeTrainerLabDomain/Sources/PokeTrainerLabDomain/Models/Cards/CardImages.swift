import Foundation

public struct CardImages: Sendable, Hashable, Codable {
    /// Verified optical material family from the printing's source, never inferred from rarity.
    public let opticalProfile: String?
    public let front: URL?
    public let foil: URL?
    public let etch: URL?
    /// Actual language when the resolved front is known to differ from the card.
    public let artworkLanguage: CardLanguage?
    /// Exact English printing, tried only after the localized candidate fails.
    public let englishFallback: URL?

    public var frontCandidates: [URL] {
        if let englishFallback, englishFallback != front {
            return [front, englishFallback].compactMap { $0 }
        }
        return [front].compactMap { $0 }
    }

    public init(front: URL?, foil: URL? = nil, etch: URL? = nil, artworkLanguage: CardLanguage? = nil, englishFallback: URL? = nil, opticalProfile: String? = nil) {
        self.opticalProfile = opticalProfile
        self.front = front
        self.foil = foil
        self.etch = etch
        self.artworkLanguage = artworkLanguage
        self.englishFallback = englishFallback
    }
}
