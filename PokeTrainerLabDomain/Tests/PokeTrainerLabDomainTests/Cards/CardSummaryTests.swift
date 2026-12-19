import XCTest
@testable import PokeTrainerLabDomain

/// The summary variants of the shopping/gap use cases must produce
/// exactly what the full-card variants produce: the projection is a
/// loading optimisation, never a behaviour change.
final class CardSummaryTests: XCTestCase {
    func test_summaryProjectionKeepsListAndArtworkFields() {
        let card = TestCardFactory.make(.init(
            id: "sv10-001_en-US",
            name: "Bulbasaur",
            foil: CardFoil(type: "holo", mask: "reverse")
        ))
        let summary = CardSummary(card: card)
        XCTAssertEqual(summary.id, card.id)
        XCTAssertEqual(summary.identity, card.identity)
        XCTAssertEqual(summary.name, card.name)
        XCTAssertEqual(summary.language, card.language)
        XCTAssertEqual(summary.setCode, card.setCode)
        XCTAssertEqual(summary.collectorNumber, card.collectorNumber)
        XCTAssertEqual(summary.foil, card.foil)
        XCTAssertEqual(summary.images, card.images)
        XCTAssertEqual(summary.sourceProvider, card.sourceMetadata.provider)
    }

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

        XCTAssertEqual(
            AnalyzeDeckGapUseCase().execute(
                deck: deck, ownerships: ownerships, summariesByVariantID: summariesByVariantID
            ),
            AnalyzeDeckGapUseCase().execute(
                deck: deck, ownerships: ownerships, cardsByVariantID: cardsByVariantID
            )
        )

        let shoppingFromSummaries = BuildShoppingListUseCase().execute(
            decks: [deck], ownerships: ownerships, summariesByVariantID: summariesByVariantID
        )
        let shoppingFromCards = BuildShoppingListUseCase().execute(
            decks: [deck], ownerships: ownerships, cardsByVariantID: cardsByVariantID
        )
        XCTAssertEqual(shoppingFromSummaries, shoppingFromCards)
        XCTAssertEqual(shoppingFromSummaries.items.first?.missing, 3)

        XCTAssertEqual(
            ExportShoppingListUseCase().execute(
                shoppingList: shoppingFromSummaries,
                representativeSummariesByDeckLimitID: ["dreepy": CardSummary(card: card)]
            ),
            ExportShoppingListUseCase().execute(
                shoppingList: shoppingFromCards,
                representativeCardsByDeckLimitID: ["dreepy": card]
            )
        )
    }
}
