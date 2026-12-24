import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class BuildShoppingListUseCaseTests {
    private let useCase = BuildShoppingListUseCase()

    @Test
    func test_whenDecksRequireDifferentCopies_thenBuysMaximumNotSum() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let deckA = makeDeck(name: "A", cards: [(pikachu, 4)])
        let deckB = makeDeck(name: "B", cards: [(pikachu, 3)])

        let list = useCase.execute(
            decks: [deckA, deckB],
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 1)],
            cardsByVariantID: ["p1": pikachu]
        )

        #expect((list.items.count) == 1)
        #expect((list.items.first?.required) == 4)
        #expect((list.items.first?.owned) == 1)
        #expect((list.items.first?.missing) == 3)
        #expect((list.items.first?.deckNames) == ["A", "B"])
        #expect((list.totalMissingCopies) == 3)
    }

    @Test
    func test_whenNoDecks_thenListIsEmpty() {
        let list = useCase.execute(decks: [], ownerships: [], cardsByVariantID: [:])
        #expect(list.isEmpty)
        #expect((list.totalMissingCopies) == 0)
    }

    @Test
    func test_whenDeckHasNoGap_thenCardIsNotListed() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let deck = makeDeck(name: "A", cards: [(pikachu, 4)])

        let list = useCase.execute(
            decks: [deck],
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 4)],
            cardsByVariantID: ["p1": pikachu]
        )

        #expect(list.isEmpty)
    }

    @Test
    func test_whenOwnedExceedsEveryRequirement_thenCardIsNotListed() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let deckA = makeDeck(name: "A", cards: [(pikachu, 2)])
        let deckB = makeDeck(name: "B", cards: [(pikachu, 3)])

        let list = useCase.execute(
            decks: [deckA, deckB],
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 5)],
            cardsByVariantID: ["p1": pikachu]
        )

        #expect(list.isEmpty)
    }

    @Test
    func test_whenOnlyOneDeckHasGap_thenOnlyThatDeckIsNamed() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let deckA = makeDeck(name: "A", cards: [(pikachu, 2)])
        let deckB = makeDeck(name: "B", cards: [(pikachu, 4)])

        let list = useCase.execute(
            decks: [deckA, deckB],
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 3)],
            cardsByVariantID: ["p1": pikachu]
        )

        #expect((list.items.first?.missing) == 1)
        #expect((list.items.first?.deckNames) == ["B"])
    }

    @Test
    func test_whenPrintingsShareDeckLimitID_thenOwnedCopiesPoolTogether() {
        let printingA = TestCardFactory.make(.init(id: "p1", name: "Pikachu", setCode: "set1"))
        let printingB = TestCardFactory.make(.init(id: "p2", name: "Pikachu", setCode: "set2"))
        #expect((printingA.identity.deckLimitID) == (printingB.identity.deckLimitID))
        let deck = makeDeck(name: "A", cards: [(printingB, 4)])

        let list = useCase.execute(
            decks: [deck],
            ownerships: [
                CardOwnership(variantID: "p1", copiesCount: 2),
                CardOwnership(variantID: "p2", copiesCount: 1)
            ],
            cardsByVariantID: ["p1": printingA, "p2": printingB]
        )

        #expect((list.items.count) == 1)
        #expect((list.items.first?.owned) == 3)
        #expect((list.items.first?.missing) == 1)
    }

    @Test
    func test_itemsAreSortedByMissingDescendingThenName() {
        let abra = TestCardFactory.make(.init(id: "a1", name: "Abra"))
        let zubat = TestCardFactory.make(.init(id: "z1", name: "Zubat"))
        let machop = TestCardFactory.make(.init(id: "m1", name: "Machop"))
        let deck = makeDeck(name: "A", cards: [(abra, 2), (zubat, 2), (machop, 4)])

        let list = useCase.execute(
            decks: [deck],
            ownerships: [],
            cardsByVariantID: ["a1": abra, "z1": zubat, "m1": machop]
        )

        #expect((list.items.map(\.name)) == ["Machop", "Abra", "Zubat"])
        #expect((list.distinctCount) == 3)
        #expect((list.totalMissingCopies) == 8)
    }

    private func makeDeck(name: String, cards: [(PokemonCard, Int)]) -> Deck {
        Deck(
            name: name,
            cards: cards.map { card, quantity in
                DeckCard(
                    variantID: card.id,
                    functionalCardID: card.identity.functionalCardID,
                    deckLimitID: card.identity.deckLimitID,
                    section: .pokemon,
                    quantity: quantity
                )
            }
        )
    }
}
