import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class AnalyzeDeckGapUseCaseTests {
    private let useCase = AnalyzeDeckGapUseCase()

    @Test
    func test_reportsRequiredAndOwnedPerDeckLimitID() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let charmander = TestCardFactory.make(.init(id: "c1", name: "Charmander"))
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "p1", functionalCardID: "fn", deckLimitID: pikachu.identity.deckLimitID,
                     section: .pokemon, quantity: 4),
            DeckCard(variantID: "c1", functionalCardID: "fn", deckLimitID: charmander.identity.deckLimitID,
                     section: .pokemon, quantity: 3)
        ])
        let analysis = useCase.execute(
            deck: deck,
            ownerships: [CardOwnership(variantID: "p1", copiesCount: 2)],
            cardsByVariantID: ["p1": pikachu, "c1": charmander]
        )
        #expect((analysis.gaps.count) == 2)
        let pikaGap = analysis.gaps.first { $0.deckLimitID == pikachu.identity.deckLimitID }
        #expect((pikaGap?.required) == 4)
        #expect((pikaGap?.owned) == 2)
        #expect((pikaGap?.missing) == 2)
        #expect((analysis.totalRequired) == 7)
        #expect((analysis.missingCount) == 2)
    }

    @Test
    func test_unknownVariantsInDeck_useDeckLimitIDAsName() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "orphan", functionalCardID: "fn",
                     deckLimitID: "missing_dlimit", section: .pokemon, quantity: 1)
        ])
        let analysis = useCase.execute(deck: deck, ownerships: [], cardsByVariantID: [:])
        #expect((analysis.gaps.first?.name) == "missing_dlimit")
    }
}

extension AnalyzeDeckGapUseCaseTests {
    @Test
    func test_extremeQuantitiesAndOwnership_saturateInsteadOfTrapping() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        func row() -> DeckCard {
            DeckCard(
                variantID: "p1", functionalCardID: "fn",
                deckLimitID: pikachu.identity.deckLimitID, section: .pokemon, quantity: Int.max
            )
        }
        let analysis = AnalyzeDeckGapUseCase().execute(
            deck: Deck(name: "Hostile", cards: [row(), row()]),
            ownerships: [
                CardOwnership(variantID: "p1", copiesCount: Int.max),
                CardOwnership(variantID: "p1", copiesCount: Int.max)
            ],
            cardsByVariantID: ["p1": pikachu]
        )
        #expect((analysis.gaps.first?.required) == (Int.max))
        #expect((analysis.gaps.first?.owned) == (Int.max))
        #expect((analysis.gaps.first?.missing) == 0)
        #expect((analysis.totalRequired) == (Int.max))
        #expect((analysis.totalOwned) == (Int.max))

        let gap = CardGap(deckLimitID: "d", name: "X", required: Int.max, owned: Int.min)
        #expect((gap.missing) == (Int.max))
        #expect((DeckGapAnalysis(gaps: [gap, gap]).totalRequired) == (Int.max))
    }
}
