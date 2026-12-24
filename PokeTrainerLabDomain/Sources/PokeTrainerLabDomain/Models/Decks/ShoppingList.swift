import Foundation

/// One deduplicated "card to buy" row, keyed on `deckLimitID` like deck
/// validation and gap analysis. `required` is the maximum copies any single
/// deck needs, not the sum across decks: the same physical copies can move
/// between decks, so buying the maximum covers every deck.
public struct ShoppingListItem: Sendable, Hashable, Identifiable, Codable {
    public var id: String { deckLimitID }

    public let deckLimitID: String
    public let name: String
    /// Maximum copies required by a single deck.
    public let required: Int
    public let owned: Int
    /// Copies in hand once loans are counted (v1.3): lent-out copies
    /// are unavailable, borrowed-in copies count without ownership.
    public let available: Int
    public let lentOut: Int
    public let borrowedIn: Int
    /// Names of the decks that need more copies than currently owned.
    public let deckNames: [String]

    public init(
        deckLimitID: String,
        name: String,
        required: Int,
        owned: Int,
        deckNames: [String],
        available: Int? = nil,
        lentOut: Int = 0,
        borrowedIn: Int = 0
    ) {
        self.deckLimitID = deckLimitID
        self.name = name
        self.required = required
        self.owned = owned
        self.deckNames = deckNames
        self.lentOut = max(0, lentOut)
        self.borrowedIn = max(0, borrowedIn)
        self.available = available.map { max(0, $0) }
            ?? max(0, max(0, owned).saturatedSubtracting(self.lentOut)
                .saturatedAdding(self.borrowedIn))
    }

    public var missing: Int { max(0, required.saturatedSubtracting(available)) }

    private enum CodingKeys: String, CodingKey {
        case deckLimitID, name, required, owned, deckNames
        case available, lentOut, borrowedIn
    }

    /// Pre-v1.3 payloads have no loan fields: they default and
    /// `available` recomputes from ownership alone.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        deckLimitID = try container.decode(String.self, forKey: .deckLimitID)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? deckLimitID
        required = try container.decodeIfPresent(Int.self, forKey: .required) ?? 0
        owned = try container.decodeIfPresent(Int.self, forKey: .owned) ?? 0
        deckNames = try container.decodeIfPresent([String].self, forKey: .deckNames) ?? []
        lentOut = max(0, try container.decodeIfPresent(Int.self, forKey: .lentOut) ?? 0)
        borrowedIn = max(0, try container.decodeIfPresent(Int.self, forKey: .borrowedIn) ?? 0)
        available = try container.decodeIfPresent(Int.self, forKey: .available).map { max(0, $0) }
            ?? max(0, max(0, owned).saturatedSubtracting(lentOut).saturatedAdding(borrowedIn))
    }
}

/// Aggregated missing cards across every deck, ready for the shop.
public struct ShoppingList: Sendable, Hashable, Codable {
    public let items: [ShoppingListItem]

    public init(items: [ShoppingListItem]) {
        self.items = items
    }

    public var isEmpty: Bool { items.isEmpty }

    /// Distinct cards to buy.
    public var distinctCount: Int { items.count }

    /// Total physical copies to buy.
    public var totalMissingCopies: Int {
        items.reduce(0) { $0 + $1.missing }
    }
}
