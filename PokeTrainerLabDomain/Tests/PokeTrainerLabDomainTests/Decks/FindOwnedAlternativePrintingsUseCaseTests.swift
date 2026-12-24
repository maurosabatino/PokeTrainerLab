import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class AlternativePrintingsUseCaseTests {
    private let useCase = FindOwnedAlternativePrintingsUseCase()

    @Test
    func test_ownedPrintingInAnotherSet_isReportedWithOwnedCopies() {
        let inDeck = TestCardFactory.make(.init(
            id: "sv1-100", name: "Boss's Orders", cardType: .trainer,
            setAbbreviation: "SVI", collectorNumberFull: "100/198"
        ))
        let alternative = TestCardFactory.make(.init(
            id: "meg-172", name: "Boss's Orders", cardType: .trainer,
            setAbbreviation: "MEG", collectorNumberFull: "172/132"
        ))
        let deckCard = makeDeckCard(for: inDeck, section: .trainer, quantity: 2)
        let deck = Deck(name: "X", cards: [deckCard])

        let result = useCase.execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "meg-172", copiesCount: 3)],
            cardsByVariantID: ["sv1-100": inDeck, "meg-172": alternative]
        )

        #expect((result.count) == 1)
        #expect((result.first?.deckCardID) == (deckCard.id))
        #expect((result.first?.deckLimitID) == (inDeck.identity.deckLimitID))
        #expect((result.first?.alternatives.map(\.card.id)) == ["meg-172"])
        #expect((result.first?.alternatives.first?.ownedCopies) == 3)
    }

    @Test
    func test_noOwnedAlternative_returnsNoEntry() {
        let inDeck = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let deck = Deck(name: "X", cards: [makeDeckCard(for: inDeck, section: .pokemon, quantity: 4)])

        let result = useCase.execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 4)],
            cardsByVariantID: ["p1": inDeck]
        )

        #expect(result.isEmpty)
    }

    @Test
    func test_alternativeInCatalogButNotOwned_isExcluded() {
        let inDeck = TestCardFactory.make(.init(id: "p1", name: "Pikachu", setAbbreviation: "SVI"))
        let notOwned = TestCardFactory.make(.init(id: "p2", name: "Pikachu", setAbbreviation: "MEG"))
        let zeroCopies = TestCardFactory.make(.init(id: "p3", name: "Pikachu", setAbbreviation: "PAL"))
        let deck = Deck(name: "X", cards: [makeDeckCard(for: inDeck, section: .pokemon, quantity: 4)])

        let result = useCase.execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "p3", copiesCount: 0)],
            cardsByVariantID: ["p1": inDeck, "p2": notOwned, "p3": zeroCopies]
        )

        #expect(result.isEmpty)
    }

    @Test
    func test_printingAlreadyInDeck_isNotAnAlternative() {
        let first = TestCardFactory.make(.init(id: "p1", name: "Pikachu", setAbbreviation: "SVI"))
        let second = TestCardFactory.make(.init(id: "p2", name: "Pikachu", setAbbreviation: "MEG"))
        let deck = Deck(name: "X", cards: [
            makeDeckCard(for: first, section: .pokemon, quantity: 2),
            makeDeckCard(for: second, section: .pokemon, quantity: 2)
        ])

        let result = useCase.execute(
            deck: deck,
            ownerships: [
                CardOwnership(variantID: "p1", copiesCount: 2),
                CardOwnership(variantID: "p2", copiesCount: 2)
            ],
            cardsByVariantID: ["p1": first, "p2": second]
        )

        #expect(result.isEmpty)
    }

    @Test
    func test_basicEnergy_hasNoAlternatives() {
        let inDeck = TestCardFactory.make(.init(
            id: "e1", name: "Basic Lightning Energy", cardType: .energy,
            setAbbreviation: "SVI", energyKind: .basic
        ))
        let alternative = TestCardFactory.make(.init(
            id: "e2", name: "Basic Lightning Energy", cardType: .energy,
            setAbbreviation: "MEG", energyKind: .basic
        ))
        let deck = Deck(name: "X", cards: [makeDeckCard(for: inDeck, section: .energy, quantity: 8)])

        let result = useCase.execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "e2", copiesCount: 12)],
            cardsByVariantID: ["e1": inDeck, "e2": alternative]
        )

        #expect(result.isEmpty)
    }

    @Test
    func test_specialEnergy_keepsOwnedAlternatives() {
        let inDeck = TestCardFactory.make(.init(
            id: "e1", name: "Jet Energy", cardType: .energy,
            setAbbreviation: "PAL", energyKind: .special
        ))
        let alternative = TestCardFactory.make(.init(
            id: "e2", name: "Jet Energy", cardType: .energy,
            setAbbreviation: "MEG", energyKind: .special
        ))
        let deck = Deck(name: "X", cards: [makeDeckCard(for: inDeck, section: .energy, quantity: 4)])

        let result = useCase.execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "e2", copiesCount: 1)],
            cardsByVariantID: ["e1": inDeck, "e2": alternative]
        )

        #expect((result.first?.alternatives.map(\.card.id)) == ["e2"])
        #expect((result.first?.alternatives.first?.ownedCopies) == 1)
    }

    @Test
    func test_multipleAlternatives_sortedBySetThenCollectorNumber() {
        let inDeck = TestCardFactory.make(.init(id: "p1", name: "Pikachu", setAbbreviation: "SVI"))
        let megHigh = TestCardFactory.make(.init(
            id: "p2", name: "Pikachu", setAbbreviation: "MEG",
            collectorNumberFull: "50/132", collectorNumberNumeric: 50
        ))
        let megLow = TestCardFactory.make(.init(
            id: "p3", name: "Pikachu", setAbbreviation: "MEG",
            collectorNumberFull: "10/132", collectorNumberNumeric: 10
        ))
        let pal = TestCardFactory.make(.init(
            id: "p4", name: "Pikachu", setAbbreviation: "PAL",
            collectorNumberFull: "5/193", collectorNumberNumeric: 5
        ))
        let deck = Deck(name: "X", cards: [makeDeckCard(for: inDeck, section: .pokemon, quantity: 4)])

        let result = useCase.execute(
            deck: deck,
            ownerships: [
                CardOwnership(variantID: "p2", copiesCount: 1),
                CardOwnership(variantID: "p3", copiesCount: 2),
                CardOwnership(variantID: "p4", copiesCount: 1)
            ],
            cardsByVariantID: ["p1": inDeck, "p2": megHigh, "p3": megLow, "p4": pal]
        )

        #expect((result.first?.alternatives.map(\.card.id)) == ["p3", "p2", "p4"])
        #expect((result.first?.alternatives.map(\.ownedCopies)) == [2, 1, 1])
    }

    @Test
    func test_ownedVariantMissingFromCatalog_isIgnored() {
        let inDeck = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let deck = Deck(name: "X", cards: [makeDeckCard(for: inDeck, section: .pokemon, quantity: 4)])

        let result = useCase.execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "ghost", copiesCount: 2)],
            cardsByVariantID: ["p1": inDeck]
        )

        #expect(result.isEmpty)
    }

    private func makeDeckCard(
        for card: PokemonCard,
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
}
