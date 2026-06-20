import Foundation

public struct CardGap: Sendable, Hashable, Codable {
    public let deckLimitID: String
    public let name: String
    public let required: Int
    public let owned: Int

    public init(deckLimitID: String, name: String, required: Int, owned: Int) {
        self.deckLimitID = deckLimitID
        self.name = name
        self.required = required
        self.owned = owned
    }

    public var missing: Int { max(0, required - owned) }
}

public struct DeckGapAnalysis: Sendable, Hashable, Codable {
    public let gaps: [CardGap]

    public init(gaps: [CardGap]) {
        self.gaps = gaps
    }

    public var totalRequired: Int {
        gaps.reduce(0) { $0 + $1.required }
    }

    public var totalOwned: Int {
        gaps.reduce(0) { $0 + min($1.owned, $1.required) }
    }

    public var missingCount: Int {
        gaps.filter { $0.missing > 0 }.count
    }
}
