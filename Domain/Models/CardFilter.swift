import Foundation

struct CardFilter: Hashable {
    var query: String
    var cardTypes: Set<CardType>
    var tags: Set<CompetitiveTag>
    var energyTypes: Set<EnergyType>
    var minimumDamage: Int?
    var maximumRetreatCost: Int?
    var onlyCardsWithAbilities: Bool
    var onlyCardsWithAttacks: Bool

    init(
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
