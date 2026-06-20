import Foundation

public struct CardFilter: Sendable, Hashable, Codable {
    public var query: String
    public var cardTypes: Set<CardType>
    public var tags: Set<CompetitiveTag>
    public var energyTypes: Set<EnergyType>
    public var minimumDamage: Int?
    public var maximumRetreatCost: Int?
    public var onlyCardsWithAbilities: Bool
    public var onlyCardsWithAttacks: Bool

    public init(
        query: String = "",
        cardTypes: Set<CardType> = [],
        tags: Set<CompetitiveTag> = [],
        energyTypes: Set<EnergyType> = [],
        minimumDamage: Int? = nil,
        maximumRetreatCost: Int? = nil,
        onlyCardsWithAbilities: Bool = false,
        onlyCardsWithAttacks: Bool = false
    ) {
        self.query = query
        self.cardTypes = cardTypes
        self.tags = tags
        self.energyTypes = energyTypes
        self.minimumDamage = minimumDamage
        self.maximumRetreatCost = maximumRetreatCost
        self.onlyCardsWithAbilities = onlyCardsWithAbilities
        self.onlyCardsWithAttacks = onlyCardsWithAttacks
    }
}
