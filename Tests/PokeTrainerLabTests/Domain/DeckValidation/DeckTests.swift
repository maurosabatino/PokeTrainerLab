import XCTest
@testable import PokeTrainerLab

final class DeckTests: XCTestCase {
    func test_sectionCounters() {
        let deck = Deck(
            name: "Counter Deck",
            cards: [
                DeckCard(
                    variantID: "pokemon_1",
                    functionalCardID: "functional_pokemon_1",
                    deckLimitID: "decklimit_pokemon_1",
                    section: .pokemon,
                    quantity: 4
                ),
                DeckCard(
                    variantID: "trainer_1",
                    functionalCardID: "functional_trainer_1",
                    deckLimitID: "decklimit_trainer_1",
                    section: .trainer,
                    quantity: 3
                ),
                DeckCard(
                    variantID: "energy_1",
                    functionalCardID: "functional_energy_1",
                    deckLimitID: "decklimit_energy_1",
                    section: .energy,
                    quantity: 2
                )
            ]
        )

        XCTAssertEqual(deck.totalCardsCount, 9)
        XCTAssertEqual(deck.pokemonCount, 4)
        XCTAssertEqual(deck.trainerCount, 3)
        XCTAssertEqual(deck.energyCount, 2)
    }
}
