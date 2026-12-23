import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class SimulateHandUseCaseTests {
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

    @Test
    func test_openingHand_drawsSevenCardsRespectingQuantities() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 42)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)

        #expect((simulation.hand.count) == (SimulateHandUseCase.openingHandSize))
        #expect((simulation.remainingDeck.count) == 53)
        #expect((simulation.deckSize) == 60)
        let handCounts = countsByVariantID(simulation.hand)
        #expect((handCounts["p1"] ?? 0) <= 4)
        #expect((handCounts["t1"] ?? 0) <= 4)
        #expect((handCounts["e1"] ?? 0) <= 52)
        // Hand + remaining deck rebuild the exact deck composition.
        #expect(countsByVariantID(simulation.hand + simulation.remainingDeck) == ["p1": 4, "t1": 4, "e1": 52])
    }

    @Test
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
        #expect(allCounts["a1"] == 3)
        #expect(allCounts["a2"] == 1)
        let poffinInHand = simulation.hand.filter { $0.deckLimitID == printA.identity.deckLimitID }.count
        #expect(poffinInHand <= 4)
    }

    @Test
    func test_sameSeed_producesSameHand() {
        let (deck, catalog) = sixtyCardDeck()
        var first = SeededRandomNumberGenerator(seed: 123)
        var second = SeededRandomNumberGenerator(seed: 123)
        let firstRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &first)
        let secondRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &second)
        #expect(firstRun == secondRun)
    }

    @Test
    func test_reshufflingWithAdvancedGenerator_producesNewHand() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 99)
        let firstRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        let secondRun = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        #expect((firstRun.hand + firstRun.remainingDeck) != (secondRun.hand + secondRun.remainingDeck))
    }

    @Test
    func test_deckSmallerThanHand_drawsWholeDeckWithoutCrashing() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu", pokemonStage: "BASIC"))
        let deck = Deck(name: "Tiny", cards: [deckCard(pikachu, section: .pokemon, quantity: 3)])
        var generator = SeededRandomNumberGenerator(seed: 1)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: ["p1": pikachu], using: &generator)

        #expect((simulation.hand.count) == 3)
        #expect(simulation.remainingDeck.isEmpty)
        #expect(!(simulation.canDrawNext))
        #expect((simulation.drawingNext()) == simulation)
    }

    @Test
    func test_emptyDeck_drawsEmptyHandAndIsNotMulligan() {
        var generator = SeededRandomNumberGenerator(seed: 1)
        let simulation = useCase.execute(deck: Deck(name: "Empty"), cardsByVariantID: [:], using: &generator)
        #expect(simulation.hand.isEmpty)
        #expect(!(simulation.isMulligan))
        #expect(!(simulation.hasBasicPokemon))
    }

    @Test
    func test_drawingNext_movesTopCardIntoHand() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 5)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        let next = simulation.drawingNext()

        #expect((next.hand.count) == 8)
        #expect((next.remainingDeck.count) == 52)
        #expect((next.hand.last) == (simulation.remainingDeck.first))
        #expect(countsByVariantID(next.hand + next.remainingDeck) == countsByVariantID(simulation.hand + simulation.remainingDeck))
    }

    @Test
    func test_groupedHand_countsSumToHandSize() {
        let (deck, catalog) = sixtyCardDeck()
        var generator = SeededRandomNumberGenerator(seed: 11)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: catalog, using: &generator)
        #expect((simulation.groupedHand.reduce(0) { $0 + $1.count }) == (simulation.hand.count))
    }

    // MARK: - Mulligan detection

    @Test
    func test_handWithBasicPokemon_isNotMulligan() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu", pokemonStage: "Basic"))
        let deck = Deck(name: "Basics", cards: [deckCard(pikachu, section: .pokemon, quantity: 60)])
        var generator = SeededRandomNumberGenerator(seed: 3)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: ["p1": pikachu], using: &generator)

        #expect(simulation.hasBasicPokemon)
        #expect((simulation.basicPokemonCount) == 7)
        #expect(!(simulation.isMulligan))
        #expect(!(simulation.basicStatusIsAmbiguous))
    }

    @Test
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

        #expect(!(simulation.hasBasicPokemon))
        #expect(simulation.isMulligan)
        #expect(!(simulation.basicStatusIsAmbiguous))
    }

    @Test
    func test_ambiguousStage_isNeitherBasicNorMulligan() {
        // A Pokémon ex can be a Basic or an evolution: stage "EX" alone
        // cannot decide the mulligan, so the simulation must say so.
        let ex = TestCardFactory.make(.init(id: "x1", name: "Miraidon ex", pokemonStage: "EX"))
        let deck = Deck(name: "Ambiguous", cards: [deckCard(ex, section: .pokemon, quantity: 60)])
        var generator = SeededRandomNumberGenerator(seed: 3)
        let simulation = useCase.execute(deck: deck, cardsByVariantID: ["x1": ex], using: &generator)

        #expect(!(simulation.hasBasicPokemon))
        #expect(!(simulation.isMulligan))
        #expect(simulation.basicStatusIsAmbiguous)
    }

    @Test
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

        #expect((simulation.hand.count) == 7)
        #expect((simulation.hand.first?.name) == "missing_dlimit")
        #expect(simulation.basicStatusIsAmbiguous)
        #expect(!(simulation.isMulligan))
    }
}
