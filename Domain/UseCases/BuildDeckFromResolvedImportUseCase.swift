import Foundation

struct BuildDeckFromResolvedImportUseCase {
    func execute(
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
