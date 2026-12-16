import Foundation

/// Finds the decks that use a card, including playable equivalent printings:
/// matching happens on `deckLimitID`, the same identity deck validation uses,
/// never on `variantID` alone. Basic Energy is included on purpose: opening a
/// basic Energy and seeing which decks play it (and how many copies) is the
/// same question as for any other card, unlike alternative-printing hints
/// where basic Energy would only be noise.
public struct FindDecksUsingCardUseCase: Sendable {
    public init() {}

    public func execute(card: PokemonCard, decks: [Deck]) -> [CardDeckUsage] {
        let deckLimitID = card.identity.deckLimitID
        return decks.compactMap { deck -> CardDeckUsage? in
            let matching = deck.cards.filter { $0.deckLimitID == deckLimitID }
            guard !matching.isEmpty else { return nil }
            return CardDeckUsage(
                deck: deck,
                requiredQuantity: matching.reduce(0) { $0 + $1.quantity },
                usesExactPrinting: matching.contains { $0.variantID == card.identity.variantID }
            )
        }
        .sorted { lhs, rhs in
            if lhs.deck.name != rhs.deck.name { return lhs.deck.name < rhs.deck.name }
            return lhs.deck.id.uuidString < rhs.deck.id.uuidString
        }
    }
}
