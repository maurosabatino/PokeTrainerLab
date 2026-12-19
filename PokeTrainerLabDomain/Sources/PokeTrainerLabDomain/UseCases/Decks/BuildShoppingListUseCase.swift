import Foundation

/// Aggregates missing cards across all decks into one deduplicated shopping
/// list. Reuses `AnalyzeDeckGapUseCase` per deck (already grouped by
/// `deckLimitID`) and keeps, per card, the maximum required by a single
/// deck rather than the sum: copies can move between decks, so the maximum
/// is what actually needs buying.
public struct BuildShoppingListUseCase: Sendable {
    private let analyzeDeckGapUseCase: AnalyzeDeckGapUseCase

    public init(analyzeDeckGapUseCase: AnalyzeDeckGapUseCase = AnalyzeDeckGapUseCase()) {
        self.analyzeDeckGapUseCase = analyzeDeckGapUseCase
    }

    public func execute(
        decks: [Deck],
        ownerships: [CardOwnership],
        cardsByVariantID: [String: PokemonCard],
        loans: [CardLoan] = []
    ) -> ShoppingList {
        execute(
            decks: decks,
            ownerships: ownerships,
            summariesByVariantID: cardsByVariantID.mapValues(CardSummary.init(card:)),
            loans: loans
        )
    }

    /// Summary variant, see `AnalyzeDeckGapUseCase`.
    /// Loan-aware (v1.3), via `AnalyzeDeckGapUseCase`: a card whose
    /// copies are lent out is shopped for, a borrowed card is not.
    public func execute(
        decks: [Deck],
        ownerships: [CardOwnership],
        summariesByVariantID: [String: CardSummary],
        loans: [CardLoan] = []
    ) -> ShoppingList {
        var aggregated: [String: ShoppingListItem] = [:]

        for deck in decks {
            let analysis = analyzeDeckGapUseCase.execute(
                deck: deck,
                ownerships: ownerships,
                summariesByVariantID: summariesByVariantID,
                loans: loans
            )
            for gap in analysis.gaps where gap.missing > 0 {
                aggregated[gap.deckLimitID] = merged(
                    existing: aggregated[gap.deckLimitID],
                    gap: gap,
                    deckName: deck.name
                )
            }
        }

        let items = aggregated.values.sorted { lhs, rhs in
            if lhs.missing != rhs.missing { return lhs.missing > rhs.missing }
            return lhs.name < rhs.name
        }
        return ShoppingList(items: items)
    }

    private func merged(
        existing: ShoppingListItem?,
        gap: CardGap,
        deckName: String
    ) -> ShoppingListItem {
        guard let existing else {
            return ShoppingListItem(
                deckLimitID: gap.deckLimitID,
                name: gap.name,
                required: gap.required,
                owned: gap.owned,
                deckNames: [deckName],
                available: gap.available,
                lentOut: gap.lentOut,
                borrowedIn: gap.borrowedIn
            )
        }
        var deckNames = existing.deckNames
        if !deckNames.contains(deckName) {
            deckNames.append(deckName)
        }
        // Ownership/availability are one physical pool shared by every
        // deck, so merging keeps them and only the requirement grows.
        return ShoppingListItem(
            deckLimitID: gap.deckLimitID,
            name: existing.name,
            required: max(existing.required, gap.required),
            owned: existing.owned,
            deckNames: deckNames,
            available: existing.available,
            lentOut: existing.lentOut,
            borrowedIn: existing.borrowedIn
        )
    }
}
