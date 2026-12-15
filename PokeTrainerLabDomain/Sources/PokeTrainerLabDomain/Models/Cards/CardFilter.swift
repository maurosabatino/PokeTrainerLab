import Foundation

/// Format restriction applied by the Search regulation-mark filter.
/// `.all` (the default) applies no restriction, so existing callers keep
/// their current behaviour; `.standard` / `.expanded` keep only cards
/// legal in that format per `ResolveCardFormatLegalityUseCase`.
public enum CardFormatFilter: String, Sendable, Hashable, Codable, CaseIterable {
    case all
    case standard
    case expanded

    /// The competitive format to check legality against, if any.
    public var deckFormat: DeckFormat? {
        switch self {
        case .all: nil
        case .standard: .standard
        case .expanded: .expanded
        }
    }
}

public struct CardFilter: Sendable, Hashable, Codable {
    public var query: String
    public var cardTypes: Set<CardType>
    public var tags: Set<CompetitiveTag>
    public var energyTypes: Set<EnergyType>
    public var minimumDamage: Int?
    public var maximumRetreatCost: Int?
    public var onlyCardsWithAbilities: Bool
    public var onlyCardsWithAttacks: Bool
    public var formatFilter: CardFormatFilter

    public init(
        query: String = "",
        cardTypes: Set<CardType> = [],
        tags: Set<CompetitiveTag> = [],
        energyTypes: Set<EnergyType> = [],
        minimumDamage: Int? = nil,
        maximumRetreatCost: Int? = nil,
        onlyCardsWithAbilities: Bool = false,
        onlyCardsWithAttacks: Bool = false,
        formatFilter: CardFormatFilter = .all
    ) {
        self.query = query
        self.cardTypes = cardTypes
        self.tags = tags
        self.energyTypes = energyTypes
        self.minimumDamage = minimumDamage
        self.maximumRetreatCost = maximumRetreatCost
        self.onlyCardsWithAbilities = onlyCardsWithAbilities
        self.onlyCardsWithAttacks = onlyCardsWithAttacks
        self.formatFilter = formatFilter
    }
}
