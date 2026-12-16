import Foundation

/// One deck that plays a given card, at the `deckLimitID` level: the deck may
/// list the exact printing the user is looking at or a playable equivalent
/// printing with the same `deckLimitID`.
public struct CardDeckUsage: Sendable, Hashable, Identifiable {
    public let deck: Deck
    /// Total copies the deck requires across every equivalent printing.
    public let requiredQuantity: Int
    /// True when the deck lists the exact printing (`variantID`), false when
    /// it only lists equivalent printings with the same `deckLimitID`.
    public let usesExactPrinting: Bool

    public var id: Deck.ID { deck.id }

    public init(deck: Deck, requiredQuantity: Int, usesExactPrinting: Bool) {
        self.deck = deck
        self.requiredQuantity = requiredQuantity
        self.usesExactPrinting = usesExactPrinting
    }
}
