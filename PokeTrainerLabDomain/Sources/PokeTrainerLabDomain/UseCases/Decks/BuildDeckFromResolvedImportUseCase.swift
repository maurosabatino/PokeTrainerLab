import Foundation

/// Materialises a `Deck` from resolved import lines. Unresolved lines are
/// preserved as `Deck.unresolvedImportLines` so the UI can prompt the user to
/// fix them without losing context.
public struct BuildDeckFromResolvedImportUseCase: Sendable {
    public init() {}

    public func execute(
        name: String,
        resolvedLines: [DeckResolvedImportLine],
        unresolvedLines: [DeckImportLine] = []
    ) -> Deck {
        Deck(
            name: name,
            cards: resolvedLines.map { resolvedLine in
                DeckCard(
                    variantID: resolvedLine.card.id,
                    functionalCardID: resolvedLine.card.identity.functionalCardID,
                    deckLimitID: resolvedLine.card.identity.deckLimitID,
                    section: resolvedLine.importLine.section,
                    quantity: resolvedLine.importLine.quantity
                )
            },
            unresolvedImportLines: unresolvedLines
        )
    }
}
