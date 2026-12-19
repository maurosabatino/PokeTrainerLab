import XCTest
@testable import PokeTrainerLabDomain

final class AnalyzeDeckGapUseCaseTests: XCTestCase {
    private let useCase = AnalyzeDeckGapUseCase()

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
        XCTAssertEqual(analysis.gaps.count, 2)
        let pikaGap = analysis.gaps.first { $0.deckLimitID == pikachu.identity.deckLimitID }
        XCTAssertEqual(pikaGap?.required, 4)
        XCTAssertEqual(pikaGap?.owned, 2)
        XCTAssertEqual(pikaGap?.missing, 2)
        XCTAssertEqual(analysis.totalRequired, 7)
        XCTAssertEqual(analysis.missingCount, 2)
    }

    func test_unknownVariantsInDeck_useDeckLimitIDAsName() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "orphan", functionalCardID: "fn",
                     deckLimitID: "missing_dlimit", section: .pokemon, quantity: 1)
        ])
        let analysis = useCase.execute(deck: deck, ownerships: [], cardsByVariantID: [:])
        XCTAssertEqual(analysis.gaps.first?.name, "missing_dlimit")
    }
}

extension AnalyzeDeckGapUseCaseTests {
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
        XCTAssertEqual(analysis.gaps.first?.required, Int.max)
        XCTAssertEqual(analysis.gaps.first?.owned, Int.max)
        XCTAssertEqual(analysis.gaps.first?.missing, 0)
        XCTAssertEqual(analysis.totalRequired, Int.max)
        XCTAssertEqual(analysis.totalOwned, Int.max)

        let gap = CardGap(deckLimitID: "d", name: "X", required: Int.max, owned: Int.min)
        XCTAssertEqual(gap.missing, Int.max)
        XCTAssertEqual(DeckGapAnalysis(gaps: [gap, gap]).totalRequired, Int.max)
    }
}
