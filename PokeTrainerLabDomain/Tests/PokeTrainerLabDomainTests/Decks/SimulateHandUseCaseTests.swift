import XCTest
@testable import PokeTrainerLabDomain

final class SimulateHandUseCaseTests: XCTestCase {
    private let useCase = SimulateHandUseCase()

    // MARK: - Fixtures

    private func deckCard(
        _ card: PokemonCard,
        section: DeckSection,
        quantity: Int
    ) -> DeckCard {
        DeckCard(
            variantID: card.id,
            functionalCardID: card.identity.functionalCardID,
            deckLimitID: card.identity.deckLimitID,
            section: section,
            quantity: quantity
        )
    }

    /// 60-card deck: 4 Pikachu (Basic) + 4 Poffin + 52 Basic Energy.
    private func sixtyCardDeck() -> (deck: Deck, catalog: [String: PokemonCard]) {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu", pokemonStage: "BASIC"))
        let poffin = TestCardFactory.make(.init(id: "t1", name: "Buddy-Buddy Poffin", cardType: .trainer))
        let energy = TestCardFactory.make(.init(id: "e1", name: "Basic Lightning Energy", cardType: .energy))
        let deck = Deck(name: "Test", cards: [
            deckCard(pikachu, section: .pokemon, quantity: 4),
            deckCard(poffin, section: .trainer, quantity: 4),
            deckCard(energy, section: .energy, quantity: 52)
        ])
        return (deck, ["p1": pikachu, "t1": poffin, "e1": energy])
    }

    private func countsByVariantID(_ cards: [SimulatedHandCard]) -> [String: Int] {
        Dictionary(grouping: cards, by: \.variantID).mapValues(\.count)
    }

    // MARK: - Drawing

    func test_openingHand_drawsSevenCardsRespectingQuantities() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 42)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)

        XCTAssertEqual(simulation.hand.count, SimulateHandUseCase.openingHandSize)
        XCTAssertEqual(simulation.remainingDeck.count, 53)
        XCTAssertEqual(simulation.deckSize, 60)
        let handCounts = countsByVariantID(simulation.hand)
        XCTAssertLessThanOrEqual(handCounts["p1"] ?? 0, 4)
        XCTAssertLessThanOrEqual(handCounts["t1"] ?? 0, 4)
        XCTAssertLessThanOrEqual(handCounts["e1"] ?? 0, 52)
        // Hand + remaining deck rebuild the exact deck composition.
        XCTAssertEqual(
            countsByVariantID(simulation.hand + simulation.remainingDeck),
            ["p1": 4, "t1": 4, "e1": 52]
        )
    }

    func test_equivalentPrintings_areDrawnPerPrintingQuantity() {
        let printA = TestCardFactory.make(.init(id: "a1", name: "Poffin", cardType: .trainer))
        let printB = TestCardFactory.make(
            .init(id: "a2", name: "Poffin", cardType: .trainer, deckLimitID: printA.identity.deckLimitID)
        )
        let energy = TestCardFactory.make(.init(id: "e1", name: "Energy", cardType: .energy))
        let deck = Deck(name: "Test", cards: [
            deckCard(printA, section: .trainer, quantity: 3),
            deckCard(printB, section: .trainer, quantity: 1),
            deckCard(energy, section: .energy, quantity: 56)
        ])
        var generator = SeededRandomNumberGenerator(seed: 7)
        let simulation = useCase.execute(
            deck: deck,
            cardsByVariantID: ["a1": printA, "a2": printB, "e1": energy],
            using: &generator
        )

        let allCounts = countsByVariantID(simulation.hand + simulation.remainingDeck)
        XCTAssertEqual(allCounts["a1"], 3)
        XCTAssertEqual(allCounts["a2"], 1)
        let poffinInHand = simulation.hand.filter { $0.deckLimitID == printA.identity.deckLimitID }.count
        XCTAssertLessThanOrEqual(poffinInHand, 4)
    }

    func test_sameSeed_producesSameHand() {
        let (deck, catalog) = sixtyCardDeck()
        var first = SeededRandomNumberGenerator(seed: 123)
        var second = SeededRandomNumberGenerator(seed: 123)
        let firstRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &first)
        let secondRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &second)
        XCTAssertEqual(firstRun, secondRun)
    }

    func test_reshufflingWithAdvancedGenerator_producesNewHand() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 99)
        let firstRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        let secondRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        XCTAssertNotEqual(firstRun.hand + firstRun.remainingDeck, secondRun.hand + secondRun.remainingDeck)
    }

    func test_deckSmallerThanHand_drawsWholeDeckWithoutCrashing() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu", pokemonStage: "BASIC"))
        let deck = Deck(name: "Tiny", cards: [deckCard(pikachu, section: .pokemon, quantity: 3)])
        var generator = SeededRandomNumberGenerator(seed: 1)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: ["p1": pikachu], using: &generator)

        XCTAssertEqual(simulation.hand.count, 3)
        XCTAssertTrue(simulation.remainingDeck.isEmpty)
        XCTAssertFalse(simulation.canDrawNext)
        XCTAssertEqual(simulation.drawingNext(), simulation)
    }

    func test_emptyDeck_drawsEmptyHandAndIsNotMulligan() {
        var generator = SeededRandomNumberGenerator(seed: 1)
        let simulation = useCase.execute(deck: Deck(name: "Empty"), cardsByVariantID: [:], using: &generator)
        XCTAssertTrue(simulation.hand.isEmpty)
        XCTAssertFalse(simulation.isMulligan)
        XCTAssertFalse(simulation.hasBasicPokemon)
    }

    func test_drawingNext_movesTopCardIntoHand() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 5)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        let next = simulation.drawingNext()

        XCTAssertEqual(next.hand.count, 8)
        XCTAssertEqual(next.remainingDeck.count, 52)
        XCTAssertEqual(next.hand.last, simulation.remainingDeck.first)
        XCTAssertEqual(
            countsByVariantID(next.hand + next.remainingDeck),
            countsByVariantID(simulation.hand + simulation.remainingDeck)
        )
    }

    func test_groupedHand_countsSumToHandSize() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 11)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        XCTAssertEqual(simulation.groupedHand.reduce(0) { $0 + $1.count }, simulation.hand.count)
    }

    // MARK: - Mulligan detection

    func test_handWithBasicPokemon_isNotMulligan() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu", pokemonStage: "Basic"))
        let deck = Deck(name: "Basics", cards: [deckCard(pikachu, section: .pokemon, quantity: 60)])
        var generator = SeededRandomNumberGenerator(seed: 3)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: ["p1": pikachu], using: &generator)

        XCTAssertTrue(simulation.hasBasicPokemon)
        XCTAssertEqual(simulation.basicPokemonCount, 7)
        XCTAssertFalse(simulation.isMulligan)
        XCTAssertFalse(simulation.basicStatusIsAmbiguous)
    }

    func test_handWithoutAnyBasic_isMulligan() {
        let raichu = TestCardFactory.make(.init(id: "r1", name: "Raichu", pokemonStage: "STAGE1"))
        let poffin = TestCardFactory.make(.init(id: "t1", name: "Poffin", cardType: .trainer))
        let energy = TestCardFactory.make(.init(id: "e1", name: "Energy", cardType: .energy))
        let deck = Deck(name: "NoBasics", cards: [
            deckCard(raichu, section: .pokemon, quantity: 4),
            deckCard(poffin, section: .trainer, quantity: 4),
            deckCard(energy, section: .energy, quantity: 52)
        ])
        var generator = SeededRandomNumberGenerator(seed: 3)
        let simulation = useCase.execute(
            deck: deck,
            cardsByVariantID: ["r1": raichu, "t1": poffin, "e1": energy],
            using: &generator
        )

        XCTAssertFalse(simulation.hasBasicPokemon)
        XCTAssertTrue(simulation.isMulligan)
        XCTAssertFalse(simulation.basicStatusIsAmbiguous)
    }

    func test_ambiguousStage_isNeitherBasicNorMulligan() {
        // A Pokémon ex can be a Basic or an evolution: stage "EX" alone
        // cannot decide the mulligan, so the simulation must say so.
        let ex = TestCardFactory.make(.init(id: "x1", name: "Miraidon ex", pokemonStage: "EX"))
        let deck = Deck(name: "Ambiguous", cards: [deckCard(ex, section: .pokemon, quantity: 60)])
        var generator = SeededRandomNumberGenerator(seed: 3)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: ["x1": ex], using: &generator)

        XCTAssertFalse(simulation.hasBasicPokemon)
        XCTAssertFalse(simulation.isMulligan)
        XCTAssertTrue(simulation.basicStatusIsAmbiguous)
    }

    func test_unknownVariantInDeck_stillDrawnWithAmbiguousBasicStatus() {
        let deck = Deck(name: "Orphan", cards: [
            DeckCard(
                variantID: "orphan",
                functionalCardID: "fn",
                deckLimitID: "missing_dlimit",
                section: .pokemon,
                quantity: 60
            )
        ])
        var generator = SeededRandomNumberGenerator(seed: 3)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: [:], using: &generator)

        XCTAssertEqual(simulation.hand.count, 7)
        XCTAssertEqual(simulation.hand.first?.name, "missing_dlimit")
        XCTAssertTrue(simulation.basicStatusIsAmbiguous)
        XCTAssertFalse(simulation.isMulligan)
    }
}
