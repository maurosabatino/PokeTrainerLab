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

    public var missing: Int {
        guard required > owned else { return 0 }
        return max(0, required.saturatedSubtracting(owned))
    }
}

public struct DeckGapAnalysis: Sendable, Hashable, Codable {
    public let gaps: [CardGap]

    public init(gaps: [CardGap]) {
        self.gaps = gaps
    }

    public var totalRequired: Int {
        Int.saturatedSum(gaps.map(\.required))
    }

    public var totalOwned: Int {
        Int.saturatedSum(gaps.map { min($0.owned, $0.required) })
    }

    public var missingCount: Int {
        gaps.filter { $0.missing > 0 }.count
    }
}
