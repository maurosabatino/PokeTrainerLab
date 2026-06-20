import Foundation

/// Compares deck composition against ownership counts at the `deckLimitID`
/// level. Identity confusion would over- or under-count copies, so we group on
/// the same key deck validation uses.
public struct AnalyzeDeckGapUseCase: Sendable {
    public init() {}

    public func execute(
        deck: Deck,
        ownerships: [CardOwnership],
        cardsByVariantID: [String: PokemonCard]
    ) -> DeckGapAnalysis {
        let ownedByDeckLimitID = buildOwnedByDeckLimitID(
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID
        )

        let groupedDeckCards = Dictionary(grouping: deck.cards, by: \.deckLimitID)

        let gaps = groupedDeckCards
            .map { deckLimitID, deckCards -> CardGap in
                let required = deckCards.reduce(0) { $0 + $1.quantity }
                let owned = ownedByDeckLimitID[deckLimitID] ?? 0
                let name = deckCards.compactMap { cardsByVariantID[$0.variantID]?.name }.first ?? deckLimitID
                return CardGap(deckLimitID: deckLimitID, name: name, required: required, owned: owned)
            }
            .sorted { $0.name < $1.name }

        return DeckGapAnalysis(gaps: gaps)
    }

    private func buildOwnedByDeckLimitID(
        ownerships: [CardOwnership],
        cardsByVariantID: [String: PokemonCard]
    ) -> [String: Int] {
        var result: [String: Int] = [:]
        for ownership in ownerships where ownership.isOwned {
            guard let card = cardsByVariantID[ownership.variantID] else { continue }
            result[card.identity.deckLimitID, default: 0] += ownership.copiesCount
        }
        return result
    }
}
