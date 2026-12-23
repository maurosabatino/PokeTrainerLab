import Foundation
import Testing
@testable import PokeTrainerLabDomain

/// Regression tests for the adversarial self-review: duplicated catalog /
/// ownership rows (corrupted sync, restore merge) must degrade, not trap.
@Suite(.serialized)
final class DuplicateCatalogSafetyTests {
    @Test
    func testSearchIndexWithDuplicateCardIDsKeepsFirst() {
        let first = TestCardFactory.make(.init(id: "dup-1", name: "Bulbasaur"))
        let second = TestCardFactory.make(.init(id: "dup-1", name: "Ivysaur"))
        let index = BuildCardSearchIndexUseCase().execute(cards: [first, second])
        #expect((index.count) == 1)
        #expect((index["dup-1"]?.cardID) == "dup-1")
    }

    @Test
    func testValidateDeckWithDuplicateCatalogIDsDoesNotTrap() {
        let card = TestCardFactory.make(.init(id: "dup-1"))
        let deck = Deck(name: "Test", cards: [
            DeckCard(variantID: "dup-1", functionalCardID: "f", deckLimitID: "d",
                     section: .pokemon, quantity: 4)
        ])
        let issues = ValidateDeckUseCase().execute(deck: deck, catalog: [card, card])
        #expect(!(issues.contains(.unresolvedVariant(variantID: "dup-1"))))
    }

    @Test
    func testOwnershipDictionaryKeepsRowWithMoreCopies() {
        let older = CardOwnership(
            variantID: "v1", copiesCount: 2,
            updatedAt: Date(timeIntervalSince1970: 200)
        )
        let richer = CardOwnership(
            variantID: "v1", copiesCount: 5,
            updatedAt: Date(timeIntervalSince1970: 100)
        )
        #expect(([older, richer].dictionaryByVariantID()["v1"]?.copiesCount) == 5)
    }

    @Test
    func testSaturatingArithmeticNeverTraps() {
        #expect((Int.max.saturatedAdding(1)) == (Int.max))
        #expect((Int.min.saturatedAdding(-1)) == (Int.min))
        #expect((Int.saturatedSum([Int.max, Int.max])) == (Int.max))
        let deck = Deck(name: "Huge", cards: [
            DeckCard(variantID: "a", functionalCardID: "f", deckLimitID: "d",
                     section: .energy, quantity: Int.max),
            DeckCard(variantID: "b", functionalCardID: "f", deckLimitID: "d",
                     section: .energy, quantity: Int.max)
        ])
        #expect((deck.totalCardsCount) == (Int.max))
    }
}
