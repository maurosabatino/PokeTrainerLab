import Foundation

/// One deck requirement vs the copies the player can actually sleeve.
///
/// `owned` is ownership; `available` is what is physically in hand once
/// loans are counted (v1.3): lent-out copies stay owned but unavailable,
/// borrowed-in copies are available without entering ownership.
/// `missing` is measured against `available`, so a deck completed with
/// borrowed cards reads complete and a deck whose copies are lent out
/// reads short. Without loans `available == owned`, as before.
public struct CardGap: Sendable, Hashable, Codable {
    public let deckLimitID: String
    public let name: String
    public let required: Int
    public let owned: Int
    /// Outstanding copies of this card lent to someone else.
    public let lentOut: Int
    /// Outstanding copies borrowed from someone else.
    public let borrowedIn: Int
    /// Copies in hand: `owned - lentOut + borrowedIn`, clamped at zero.
    public let available: Int

    public init(
        deckLimitID: String, name: String, required: Int, owned: Int,
        lentOut: Int = 0, borrowedIn: Int = 0, available: Int? = nil
    ) {
        self.deckLimitID = deckLimitID
        self.name = name
        self.required = required
        self.owned = owned
        self.lentOut = max(0, lentOut)
        self.borrowedIn = max(0, borrowedIn)
        self.available = available.map { max(0, $0) }
            ?? max(0, max(0, owned).saturatedSubtracting(self.lentOut)
                .saturatedAdding(self.borrowedIn))
    }

    public var missing: Int {
        guard required > available else { return 0 }
        return max(0, required.saturatedSubtracting(available))
    }

    private enum CodingKeys: String, CodingKey {
        case deckLimitID, name, required, owned, lentOut, borrowedIn, available
    }

    /// Payloads written before loan-aware gap analysis carry only
    /// `required`/`owned`; the loan fields default and `available`
    /// recomputes from them.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        deckLimitID = try container.decode(String.self, forKey: .deckLimitID)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? deckLimitID
        required = try container.decodeIfPresent(Int.self, forKey: .required) ?? 0
        owned = try container.decodeIfPresent(Int.self, forKey: .owned) ?? 0
        lentOut = max(0, try container.decodeIfPresent(Int.self, forKey: .lentOut) ?? 0)
        borrowedIn = max(0, try container.decodeIfPresent(Int.self, forKey: .borrowedIn) ?? 0)
        available = try container.decodeIfPresent(Int.self, forKey: .available).map { max(0, $0) }
            ?? max(0, max(0, owned).saturatedSubtracting(lentOut).saturatedAdding(borrowedIn))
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

    /// Copies in hand toward this deck, loans counted (see `CardGap`).
    public var totalAvailable: Int {
        Int.saturatedSum(gaps.map { min($0.available, $0.required) })
    }

    public var missingCount: Int {
        gaps.filter { $0.missing > 0 }.count
    }
}
