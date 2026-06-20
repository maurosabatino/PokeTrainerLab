import Foundation

public struct CardWeakness: Sendable, Hashable, Codable {
    public let types: [EnergyType]
    public let operatorSymbol: String?
    public let amount: Int?

    public init(types: [EnergyType], operatorSymbol: String? = nil, amount: Int? = nil) {
        self.types = types
        self.operatorSymbol = operatorSymbol
        self.amount = amount
    }
}

public struct PokemonDetails: Sendable, Hashable, Codable {
    public let stage: String?
    public let stageText: String?
    public let hp: Int?
    public let types: [EnergyType]
    public let weakness: CardWeakness?
    public let retreatCost: Int?

    public init(
        stage: String? = nil,
        stageText: String? = nil,
        hp: Int? = nil,
        types: [EnergyType] = [],
        weakness: CardWeakness? = nil,
        retreatCost: Int? = nil
    ) {
        self.stage = stage
        self.stageText = stageText
        self.hp = hp
        self.types = types
        self.weakness = weakness
        self.retreatCost = retreatCost
    }
}
