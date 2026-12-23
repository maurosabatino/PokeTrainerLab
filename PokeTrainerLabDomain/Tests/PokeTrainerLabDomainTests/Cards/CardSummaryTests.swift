import Foundation
import Testing
@testable import PokeTrainerLabDomain

/// The summary variants of the shopping/gap use cases must produce
/// exactly what the full-card variants produce: the projection is a
/// loading optimisation, never a behaviour change.
@Suite(.serialized)
final class CardSummaryTests {
    @Test
    func test_summaryProjectionKeepsListAndArtworkFields() {
        let card = TestCardFactory.make(.init(
            id: "sv10-001_en-US",
            name: "Bulbasaur",
            foil: CardFoil(type: "holo", mask: "reverse")
        ))
        let summary = CardSummary(card: card)
        #expect((summary.id) == (card.id))
        #expect((summary.identity) == (card.identity))
        #expect((summary.name) == (card.name))
        #expect((summary.language) == (card.language))
        #expect((summary.setCode) == (card.setCode))
        #expect((summary.collectorNumber) == (card.collectorNumber))
        #expect((summary.foil) == (card.foil))
        #expect((summary.images) == (card.images))
        #expect((summary.sourceProvider) == (card.sourceMetadata.provider))
    }

    @Test
    func test_shoppingAndGapUseCases_summaryVariantMatchesFullCardVariant() {
        let card = TestCardFactory.make(.init(id: "a", name: "Dreepy", deckLimitID: "dreepy"))
        let deck = Deck(name: "Dragapult", cards: [
            DeckCard(
                variantID: card.id, functionalCardID: card.identity.functionalCardID,
                deckLimitID: "dreepy", section: .pokemon, quantity: 4
            )
        ])
        let ownerships = [CardOwnership(variantID: card.id, copiesCount: 1)]
        let cardsByVariantID = [card.id: card]
        let summariesByVariantID = [card.id: CardSummary(card: card)]

        #expect((AnalyzeDeckGapUseCase().execute(
            deck: deck, ownerships: ownerships, summariesByVariantID: summariesByVariantID
        )) == (AnalyzeDeckGapUseCase().execute(
            deck: deck, ownerships: ownerships, cardsByVariantID: cardsByVariantID
        )))

        let shoppingFromSummaries = BuildShoppingListUseCase().execute(
            decks: [deck], ownerships: ownerships, summariesByVariantID: summariesByVariantID
        )
        let shoppingFromCards = BuildShoppingListUseCase().execute(
            decks: [deck], ownerships: ownerships, cardsByVariantID: cardsByVariantID
        )
        #expect(shoppingFromSummaries == shoppingFromCards)
        #expect((shoppingFromSummaries.items.first?.missing) == 3)

        #expect((ExportShoppingListUseCase().execute(
            shoppingList: shoppingFromSummaries,
            representativeSummariesByDeckLimitID: ["dreepy": CardSummary(card: card)]
        )) == (ExportShoppingListUseCase().execute(
            shoppingList: shoppingFromCards,
            representativeCardsByDeckLimitID: ["dreepy": card]
        )))
    }
}
