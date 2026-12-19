import Foundation

/// Pre-computed projection of a card used to evaluate `CardFilter` quickly.
/// Built once per card by `BuildCardSearchIndexUseCase`; consumers pass the
/// index map into `FilterCardsUseCase` instead of recomputing per call.
public struct CardSearchIndex: Sendable, Hashable, Codable {
    public let cardID: PokemonCard.ID
    public let variantID: String
    public let functionalCardID: String
    public let deckLimitID: String
    public let localizedNameKey: String
    public let normalizedText: String
    public let category: CardCategory
    public let tags: Set<CompetitiveTag>
    public let attackNames: [String]
    public let abilityNames: [String]
    public let maxAttackDamage: Int?
    public let retreatCost: Int?
    public let energyTypes: Set<EnergyType>

    public init(
        cardID: PokemonCard.ID,
        variantID: String,
        functionalCardID: String,
        deckLimitID: String,
        localizedNameKey: String,
        normalizedText: String,
        category: CardCategory,
        tags: Set<CompetitiveTag>,
        attackNames: [String],
        abilityNames: [String],
        maxAttackDamage: Int?,
        retreatCost: Int?,
        energyTypes: Set<EnergyType>
    ) {
        self.cardID = cardID
        self.variantID = variantID
        self.functionalCardID = functionalCardID
        self.deckLimitID = deckLimitID
        self.localizedNameKey = localizedNameKey
        self.normalizedText = normalizedText
        self.category = category
        self.tags = tags
        self.attackNames = attackNames
        self.abilityNames = abilityNames
        self.maxAttackDamage = maxAttackDamage
        self.retreatCost = retreatCost
        self.energyTypes = energyTypes
    }

    public func matches(_ query: String) -> Bool {
        matches(normalizedQuery: query.normalizedForSearch)
    }

    /// Hot path for catalog scans: caller folds the query once instead
    /// of per card (performance audit 2026-12-19).
    public func matches(normalizedQuery: String) -> Bool {
        guard !normalizedQuery.isEmpty else { return true }
        return normalizedText.contains(normalizedQuery)
    }
}
