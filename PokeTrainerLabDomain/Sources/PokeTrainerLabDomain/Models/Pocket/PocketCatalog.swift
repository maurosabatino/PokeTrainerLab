import Foundation

/// A digital game catalog, deliberately not a PokemonCard or CardSet.
/// Its identities can never enter physical ownership or Standard deck validation.
public struct PocketCatalog: Codable, Sendable {
    public let schemaVersion: Int
    public let sets: [PocketSet]
}

public struct PocketSet: Codable, Sendable, Identifiable {
    public var id: String { code }
    public let code: String
    public let series: String
    public let name: String
    public let englishName: String
    public let releaseDate: String
    public let cards: [PocketCard]
}

public struct PocketCard: Codable, Sendable, Identifiable {
    public var id: Int { number }
    public let number: Int
    public let name: String
    public let englishName: String
    public let rarity: String?
    public let packs: [String]
    public let localizedImage: URL?
    public let englishImage: URL?
    public let element: String?
    public let cardType: String?
    public let stage: String?
    public let health: Int?
    public let retreatCost: Int?
    public let weakness: String?

    public var numberLabel: String { String(format: "%03d", number) }
    public var imageCandidates: [URL] { [localizedImage, englishImage].compactMap { $0 } }
    public var rarityLabel: String {
        switch rarity {
        case "C": "◇"
        case "U": "◇◇"
        case "R": "◇◇◇"
        case "RR": "◇◇◇◇"
        case "AR": "★"
        case "SR", "SAR": "★★"
        case "IM": "★★★ · Immersiva"
        case "UR": "♛"
        case "S": "✦"
        case "SSR": "✦✦"
        default: rarity ?? ""
        }
    }
}

public protocol PocketCatalogRepository: Sendable {
    func catalog() async throws -> PocketCatalog
}
