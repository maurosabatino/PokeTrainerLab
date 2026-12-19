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
        execute(
            deck: deck,
            ownerships: ownerships,
            summariesByVariantID: cardsByVariantID.mapValues(CardSummary.init(card:))
        )
    }

    /// Summary variant: gap analysis only needs identity and name, so
    /// callers with a lightweight catalog projection never decode the
    /// full card payloads.
    public func execute(
        deck: Deck,
        ownerships: [CardOwnership],
        summariesByVariantID: [String: CardSummary]
    ) -> DeckGapAnalysis {
        let cardsByVariantID = summariesByVariantID
        let ownedByDeckLimitID = buildOwnedByDeckLimitID(
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID
        )

        let groupedDeckCards = Dictionary(grouping: deck.cards, by: \.deckLimitID)

        let gaps = groupedDeckCards
            .map { deckLimitID, deckCards -> CardGap in
                let required = Int.saturatedSum(deckCards.map(\.quantity))
                let owned = ownedByDeckLimitID[deckLimitID] ?? 0
                let name = deckCards.compactMap { cardsByVariantID[$0.variantID]?.name }.first ?? deckLimitID
                return CardGap(deckLimitID: deckLimitID, name: name, required: required, owned: owned)
            }
            .sorted { $0.name < $1.name }

        return DeckGapAnalysis(gaps: gaps)
    }

    private func buildOwnedByDeckLimitID(
        ownerships: [CardOwnership],
        cardsByVariantID: [String: CardSummary]
    ) -> [String: Int] {
        var result: [String: Int] = [:]
        for ownership in ownerships where ownership.isOwned {
            guard let card = cardsByVariantID[ownership.variantID] else { continue }
            let key = card.identity.deckLimitID
            result[key] = (result[key] ?? 0).saturatedAdding(ownership.copiesCount)
        }
        return result
    }
}
