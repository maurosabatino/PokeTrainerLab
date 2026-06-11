import XCTest
@testable import PokeTrainerLab

final class ExportDeckUseCaseTests: XCTestCase {
    private let sut = ExportDeckUseCase()

    func test_execute_emptyDeck_returnsHeaderOnly() {
        let deck = Deck(name: "Empty Deck", cards: [])
        let result = sut.execute(deck: deck, cardsByVariantID: [:])

        XCTAssertTrue(result.hasPrefix("Pokémon: 0\nTrainer: 0\nEnergia: 0"))
        // No extra content beyond header
        XCTAssertEqual(result, "Pokémon: 0\nTrainer: 0\nEnergia: 0")
    }

    func test_execute_correctLineFormat() {
        let card = TestPokemonCardFactory.make(
            id: "sfa_92",
            name: "Dragapult ex",
            cardType: .pokemon,
            setCode: "sfa",
            collectorNumber: "92",
            functionalCardID: "func_dragapult",
            deckLimitID: "limit_dragapult-ex"
        )

        let deck = Deck(
            name: "Test Deck",
            cards: [
                DeckCard(
                    variantID: card.id,
                    functionalCardID: card.identity.functionalCardID,
                    deckLimitID: card.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 2
                )
            ]
        )

        let result = sut.execute(deck: deck, cardsByVariantID: [card.id: card])

        XCTAssertTrue(
            result.contains("2 Dragapult ex SFA 92"),
            "Expected '2 Dragapult ex SFA 92' but got:\n\(result)"
        )
    }

    func test_execute_correctGroupOrder_pokemonTrainerEnergy() {
        let pokemon = TestPokemonCardFactory.make(
            id: "sfa_92",
            name: "Dragapult ex",
            cardType: .pokemon,
            setCode: "SFA",
            collectorNumber: "92",
            functionalCardID: "func_dragapult",
            deckLimitID: "limit_dragapult-ex"
        )

        let trainer = TestPokemonCardFactory.make(
            id: "obe_178",
            name: "Professor's Research",
            cardType: .trainer,
            setCode: "OBE",
            collectorNumber: "178",
            functionalCardID: "func_professors_research",
            deckLimitID: "limit_professors-research"
        )

        let energy = TestPokemonCardFactory.make(
            id: "sve_7",
            name: "Psychic Energy",
            cardType: .energy,
            setCode: "SVE",
            collectorNumber: "7",
            functionalCardID: "func_psychic_energy",
            deckLimitID: "limit_psychic-energy",
            energyDetails: EnergyDetails(kind: .basic)
        )

        let deck = Deck(
            name: "Sorted Deck",
            cards: [
                DeckCard(
                    variantID: energy.id,
                    functionalCardID: energy.identity.functionalCardID,
                    deckLimitID: energy.identity.deckLimitID,
                    section: .energy,
                    quantity: 10
                ),
                DeckCard(
                    variantID: trainer.id,
                    functionalCardID: trainer.identity.functionalCardID,
                    deckLimitID: trainer.identity.deckLimitID,
                    section: .trainer,
                    quantity: 4
                ),
                DeckCard(
                    variantID: pokemon.id,
                    functionalCardID: pokemon.identity.functionalCardID,
                    deckLimitID: pokemon.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 2
                )
            ]
        )

        let cardsByVariantID: [String: PokemonCard] = [
            pokemon.id: pokemon,
            trainer.id: trainer,
            energy.id: energy
        ]

        let result = sut.execute(deck: deck, cardsByVariantID: cardsByVariantID)
        let lines = result.components(separatedBy: "\n").filter { !$0.isEmpty }

        let pokemonIndex = lines.firstIndex(where: { $0.contains("Dragapult ex") })
        let trainerIndex = lines.firstIndex(where: { $0.contains("Professor's Research") })
        let energyIndex = lines.firstIndex(where: { $0.contains("Psychic Energy") })

        XCTAssertNotNil(pokemonIndex)
        XCTAssertNotNil(trainerIndex)
        XCTAssertNotNil(energyIndex)

        if let pi = pokemonIndex, let ti = trainerIndex, let ei = energyIndex {
            XCTAssertLessThan(pi, ti, "Pokémon should appear before Trainer")
            XCTAssertLessThan(ti, ei, "Trainer should appear before Energy")
        }
    }

    func test_execute_setCodeUppercased() {
        let card = TestPokemonCardFactory.make(
            id: "sfa_84",
            name: "Pidgey",
            cardType: .pokemon,
            setCode: "sfa",
            collectorNumber: "84",
            functionalCardID: "func_pidgey",
            deckLimitID: "limit_pidgey"
        )

        let deck = Deck(
            name: "Uppercase Test",
            cards: [
                DeckCard(
                    variantID: card.id,
                    functionalCardID: card.identity.functionalCardID,
                    deckLimitID: card.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 4
                )
            ]
        )

        let result = sut.execute(deck: deck, cardsByVariantID: [card.id: card])

        XCTAssertTrue(result.contains("SFA"), "Set code should be uppercased")
        XCTAssertFalse(result.contains("sfa "), "Set code should not appear lowercase")
    }
}
