import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class FindDecksUsingCardUseCaseTests {
    private let useCase = FindDecksUsingCardUseCase()

    private func deckCard(
        variantID: String,
        deckLimitID: String,
        section: DeckSection = .trainer,
        quantity: Int
    ) -> DeckCard {
        DeckCard(
            variantID: variantID,
            functionalCardID: "fn_\(deckLimitID)",
            deckLimitID: deckLimitID,
            section: section,
            quantity: quantity
        )
    }

    @Test
    func test_exactPrintingInDeck_returnsUsageWithQuantity() {
        let card = TestCardFactory.make(.init(id: "sv1-196", name: "Ultra Ball", cardType: .trainer))
        let deck = Deck(name: "Charizard", cards: [
            deckCard(variantID: card.id, deckLimitID: card.identity.deckLimitID, quantity: 4)
        ])

        let usages = useCase.execute(card: card, decks: [deck])

        #expect((usages.count) == 1)
        #expect((usages.first?.deck.id) == (deck.id))
        #expect((usages.first?.requiredQuantity) == 4)
        #expect((usages.first?.usesExactPrinting) == true)
    }

    @Test
    func test_equivalentPrintingWithSameDeckLimitID_matchesWithoutExactPrinting() {
        let card = TestCardFactory.make(.init(id: "meg-114", name: "Ultra Ball", cardType: .trainer))
        let deck = Deck(name: "Gardevoir", cards: [
            deckCard(variantID: "sv1-196", deckLimitID: card.identity.deckLimitID, quantity: 3)
        ])

        let usages = useCase.execute(card: card, decks: [deck])

        #expect((usages.count) == 1)
        #expect((usages.first?.requiredQuantity) == 3)
        #expect((usages.first?.usesExactPrinting) == false)
    }

    @Test
    func test_noDeckUsesCard_returnsEmpty() {
        let card = TestCardFactory.make(.init(id: "sv1-196", name: "Ultra Ball", cardType: .trainer))
        let deck = Deck(name: "Charizard", cards: [
            deckCard(variantID: "p1", deckLimitID: "deck_pikachu", section: .pokemon, quantity: 4)
        ])

        #expect(useCase.execute(card: card, decks: [deck]).isEmpty)
        #expect(useCase.execute(card: card, decks: []).isEmpty)
    }

    @Test
    func test_multipleDecks_sortedByNameWithPerDeckQuantities() {
        let card = TestCardFactory.make(.init(id: "sv1-196", name: "Ultra Ball", cardType: .trainer))
        let limitID = card.identity.deckLimitID
        let zeta = Deck(name: "Zeta", cards: [deckCard(variantID: card.id, deckLimitID: limitID, quantity: 2)])
        let alpha = Deck(name: "Alpha", cards: [deckCard(variantID: "meg-114", deckLimitID: limitID, quantity: 4)])
        let unused = Deck(name: "Beta", cards: [
            deckCard(variantID: "p1", deckLimitID: "deck_pikachu", section: .pokemon, quantity: 1)
        ])

        let usages = useCase.execute(card: card, decks: [zeta, unused, alpha])

        #expect((usages.map(\.deck.name)) == ["Alpha", "Zeta"])
        #expect((usages.map(\.requiredQuantity)) == [4, 2])
        #expect((usages.map(\.usesExactPrinting)) == [false, true])
    }

    @Test
    func test_mixedPrintingsInSameDeck_quantitiesAreSummed() {
        let card = TestCardFactory.make(.init(id: "meg-114", name: "Ultra Ball", cardType: .trainer))
        let limitID = card.identity.deckLimitID
        let deck = Deck(name: "Charizard", cards: [
            deckCard(variantID: card.id, deckLimitID: limitID, quantity: 1),
            deckCard(variantID: "sv1-196", deckLimitID: limitID, quantity: 3)
        ])

        let usages = useCase.execute(card: card, decks: [deck])

        #expect((usages.count) == 1)
        #expect((usages.first?.requiredQuantity) == 4)
        #expect((usages.first?.usesExactPrinting) == true)
    }

    @Test
    func test_basicEnergy_matchesDecksPlayingIt() {
        let energy = TestCardFactory.make(
            .init(id: "sve-2", name: "Fire Energy", cardType: .energy, energyKind: .basic)
        )
        let deck = Deck(name: "Charizard", cards: [
            deckCard(
                variantID: "base-98",
                deckLimitID: energy.identity.deckLimitID,
                section: .energy,
                quantity: 8
            )
        ])

        let usages = useCase.execute(card: energy, decks: [deck])

        #expect((usages.count) == 1)
        #expect((usages.first?.requiredQuantity) == 8)
        #expect((usages.first?.usesExactPrinting) == false)
    }

    @Test
    func test_differentCardWithSimilarName_doesNotMatch() {
        let card = TestCardFactory.make(.init(id: "sv1-196", name: "Ultra Ball", cardType: .trainer))
        let deck = Deck(name: "Charizard", cards: [
            deckCard(variantID: "sv1-197", deckLimitID: "deck_great ball", quantity: 4)
        ])

        #expect(useCase.execute(card: card, decks: [deck]).isEmpty)
    }
}
