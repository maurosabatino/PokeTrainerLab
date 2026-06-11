import XCTest
@testable import PokeTrainerLab

final class BuildDeckFromResolvedImportUseCaseTests: XCTestCase {
    func test_execute_buildsDeckCardsFromResolvedLines() {
        let sut = BuildDeckFromResolvedImportUseCase()

        let card = TestPokemonCardFactory.make(
            id: "por_62",
            name: "Meowth ex",
            cardType: .pokemon,
            setCode: "POR",
            collectorNumber: "62",
            functionalCardID: "tcgl_archetype_meowth_ex",
            deckLimitID: "decklimit_pokemon_meowth-ex"
        )

        let importLine = DeckImportLine(
            quantity: 2,
            name: "Meowth ex",
            setCode: "POR",
            collectorNumber: "62",
            section: .pokemon
        )

        let deck = sut.execute(
            name: "Imported Deck",
            resolvedLines: [
                DeckResolvedImportLine(
                    importLine: importLine,
                    card: card
                )
            ]
        )

        XCTAssertEqual(deck.name, "Imported Deck")
        XCTAssertEqual(deck.cards.count, 1)
        XCTAssertEqual(deck.cards.first?.variantID, "por_62")
        XCTAssertEqual(deck.cards.first?.functionalCardID, "tcgl_archetype_meowth_ex")
        XCTAssertEqual(deck.cards.first?.deckLimitID, "decklimit_pokemon_meowth-ex")
        XCTAssertEqual(deck.cards.first?.section, .pokemon)
        XCTAssertEqual(deck.cards.first?.quantity, 2)
    }
}
