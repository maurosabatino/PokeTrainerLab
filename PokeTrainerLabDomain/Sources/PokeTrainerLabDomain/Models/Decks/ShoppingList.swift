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
    /// Names of the decks that need more copies than currently owned.
    public let deckNames: [String]

    public init(
        deckLimitID: String,
        name: String,
        required: Int,
        owned: Int,
        deckNames: [String]
    ) {
        self.deckLimitID = deckLimitID
        self.name = name
        self.required = required
        self.owned = owned
        self.deckNames = deckNames
    }

    public var missing: Int { max(0, required - owned) }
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
