import Foundation

/// A digital game catalog, deliberately not a PokemonCard or CardSet.
/// Its identities can never enter physical ownership or Standard deck validation.
public struct PocketCatalog: Codable, Sendable {
    public let schemaVersion: Int
    public let sets: [PocketSet]

    public init(schemaVersion: Int, sets: [PocketSet]) {
        self.schemaVersion = schemaVersion
        self.sets = sets
    }

    /// Sections are determined from the complete catalog, not the filtered
    /// results. Special sets inherit the season active on their release date.
    public func sections(search: String = "", sortByName: Bool = false) -> [PocketSeriesSection] {
        let regular = Dictionary(grouping: sets.filter { !$0.isSpecial }, by: \.series)
        let starts = regular.compactMapValues { $0.map(\.releaseDate).min() }
        func section(for set: PocketSet) -> String {
            guard set.isSpecial else { return set.series }
            return starts.filter { $0.value <= set.releaseDate }
                .max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? set.series
        }
        let grouped = Dictionary(grouping: sets, by: section(for:))
        let query = search.normalizedForSearch
        return grouped.sorted { left, right in
            let leftStart = left.value.map(\.releaseDate).min() ?? ""
            let rightStart = right.value.map(\.releaseDate).min() ?? ""
            return (leftStart, left.key) > (rightStart, right.key)
        }.compactMap { series, entries in
            let matching = entries.filter { set in
                query.isEmpty || [set.code, set.name, set.englishName, "Serie \(series)"].contains {
                    $0.normalizedForSearch.contains(query)
                }
            }
            guard !matching.isEmpty else { return nil }
            let sorted = matching.sorted { left, right in
                if sortByName {
                    let order = left.name.localizedStandardCompare(right.name)
                    return order == .orderedSame ? left.code < right.code : order == .orderedAscending
                }
                // Promos are a rolling checklist, not a regular release.
                if left.isPromo != right.isPromo { return !left.isPromo }
                if left.releaseDate != right.releaseDate { return left.releaseDate > right.releaseDate }
                if left.isSpecial != right.isSpecial { return !left.isSpecial }
                return left.code < right.code
            }
            return PocketSeriesSection(series: series, sets: sorted)
        }
    }
}

public struct PocketSeriesSection: Sendable, Identifiable {
    public var id: String { series }
    public let series: String
    public let sets: [PocketSet]
}

public struct PocketSet: Codable, Sendable, Identifiable {
    public var id: String { code }
    public let code: String
    public let series: String
    public let name: String
    public let englishName: String
    public let releaseDate: String
    public let localizedLogo: URL?
    public let englishLogo: URL?
    public let cards: [PocketCard]
    /// Populated only on an index summary; the full set has authoritative cards.
    public let declaredCardCount: Int?
    public var cardCount: Int { declaredCardCount ?? cards.count }

    public init(code: String, series: String, name: String, englishName: String, releaseDate: String,
                localizedLogo: URL?, englishLogo: URL?, cards: [PocketCard], declaredCardCount: Int? = nil) {
        self.code = code
        self.series = series
        self.name = name
        self.englishName = englishName
        self.releaseDate = releaseDate
        self.localizedLogo = localizedLogo
        self.englishLogo = englishLogo
        self.cards = cards
        self.declaredCardCount = declaredCardCount
    }

    public var logoCandidates: [URL] { [localizedLogo, englishLogo].compactMap { $0 } }
    public var isPromo: Bool { code.hasPrefix("P-") }
    var isSpecial: Bool { series.caseInsensitiveCompare("Special") == .orderedSame }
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
    func catalogSummaries() async throws -> PocketCatalog
    func set(code: String) async throws -> PocketSet?
}

public extension PocketCatalogRepository {
    func catalogSummaries() async throws -> PocketCatalog { try await catalog() }
    func set(code: String) async throws -> PocketSet? { try await catalog().sets.first { $0.code == code } }
}
