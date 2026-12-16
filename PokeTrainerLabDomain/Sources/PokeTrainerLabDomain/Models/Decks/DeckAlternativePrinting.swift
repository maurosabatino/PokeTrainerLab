import Foundation

/// An owned printing that can stand in for a deck card: same `deckLimitID`
/// (so it counts toward the same copy limit), different `variantID`.
public struct OwnedAlternativePrinting: Sendable, Hashable, Identifiable {
    public let card: PokemonCard
    public let ownedCopies: Int

    public var id: PokemonCard.ID { card.id }

    public init(card: PokemonCard, ownedCopies: Int) {
        self.card = card
        self.ownedCopies = ownedCopies
    }
}

/// Owned alternative printings for one entry of a deck list.
/// Only deck cards with at least one alternative get an entry.
public struct DeckCardAlternativePrintings: Sendable, Hashable, Identifiable {
    public let deckCardID: DeckCard.ID
    public let deckLimitID: String
    public let alternatives: [OwnedAlternativePrinting]

    public var id: DeckCard.ID { deckCardID }

    public init(
        deckCardID: DeckCard.ID,
        deckLimitID: String,
        alternatives: [OwnedAlternativePrinting]
    ) {
        self.deckCardID = deckCardID
        self.deckLimitID = deckLimitID
        self.alternatives = alternatives
    }
}
