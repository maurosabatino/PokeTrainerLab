import Foundation

public struct CardDamage: Sendable, Hashable, Codable {
    public let amount: Int?
    public let rawValue: String?

    public init(amount: Int?, rawValue: String?) {
        self.amount = amount
        self.rawValue = rawValue
    }
}

public struct CardAttack: Sendable, Hashable, Codable {
    public let name: String
    public let text: String?
    public let cost: [EnergyType]
    public let damage: CardDamage?

    public init(name: String, text: String? = nil, cost: [EnergyType] = [], damage: CardDamage? = nil) {
        self.name = name
        self.text = text
        self.cost = cost
        self.damage = damage
    }
}

public struct CardAbility: Sendable, Hashable, Codable {
    public let name: String
    public let text: String?

    public init(name: String, text: String? = nil) {
        self.name = name
        self.text = text
    }
}

public struct CardTextBox: Sendable, Hashable, Codable {
    public let kind: String
    public let name: String?
    public let text: String?

    public init(kind: String, name: String? = nil, text: String? = nil) {
        self.kind = kind
        self.name = name
        self.text = text
    }
}

public enum CardRuleBlock: Sendable, Hashable, Codable {
    case attack(CardAttack)
    case ability(CardAbility)
    case textBox(CardTextBox)
    case reminder(CardTextBox)
    case unknown(CardTextBox)
}
