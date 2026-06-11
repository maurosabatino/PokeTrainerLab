import XCTest
@testable import PokeTrainerLab

final class AnalyzeDeckGapUseCaseTests: XCTestCase {
    private let sut = AnalyzeDeckGapUseCase()

    func test_execute_completeDeck_noMissingCards() {
        let card = TestPokemonCardFactory.make(
            id: "sfa_92",
            name: "Dragapult ex",
            cardType: .pokemon,
            setCode: "SFA",
            collectorNumber: "92",
            functionalCardID: "functional_dragapult_ex",
            deckLimitID: "decklimit_dragapult-ex"
        )

        let deck = Deck(
            name: "Full Deck",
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

        let ownerships = [CardOwnership(variantID: card.id, copiesCount: 4)]
        let analysis = sut.execute(
            deck: deck,
            ownerships: ownerships,
            cardsByVariantID: [card.id: card]
        )

        XCTAssertEqual(analysis.missingCount, 0)
        XCTAssertEqual(analysis.totalRequired, 4)
        XCTAssertEqual(analysis.totalOwned, 4)
    }

    func test_execute_partialOwnership_reportsMissingCards() {
        let card = TestPokemonCardFactory.make(
            id: "sfa_92",
            name: "Dragapult ex",
            cardType: .pokemon,
            setCode: "SFA",
            collectorNumber: "92",
            functionalCardID: "functional_dragapult_ex",
            deckLimitID: "decklimit_dragapult-ex"
        )

        let deck = Deck(
            name: "Partial Deck",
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

        let ownerships = [CardOwnership(variantID: card.id, copiesCount: 2)]
        let analysis = sut.execute(
            deck: deck,
            ownerships: ownerships,
            cardsByVariantID: [card.id: card]
        )

        XCTAssertEqual(analysis.missingCount, 1)
        XCTAssertEqual(analysis.totalRequired, 4)
        XCTAssertEqual(analysis.totalOwned, 2)

        let gap = analysis.gaps.first { $0.deckLimitID == card.identity.deckLimitID }
        XCTAssertNotNil(gap)
        XCTAssertEqual(gap?.missing, 2)
        XCTAssertEqual(gap?.required, 4)
        XCTAssertEqual(gap?.owned, 2)
    }

    func test_execute_multipleVariantsSameDeckLimitID_ownershipAggregated() {
        let regularVariant = TestPokemonCardFactory.make(
            id: "sfa_92",
            name: "Dragapult ex",
            cardType: .pokemon,
            setCode: "SFA",
            collectorNumber: "92",
            functionalCardID: "functional_dragapult_ex_regular",
            deckLimitID: "decklimit_dragapult-ex"
        )

        let fullArtVariant = TestPokemonCardFactory.make(
            id: "sfa_130",
            name: "Dragapult ex",
            cardType: .pokemon,
            setCode: "SFA",
            collectorNumber: "130",
            functionalCardID: "functional_dragapult_ex_fullart",
            deckLimitID: "decklimit_dragapult-ex"
        )

        let deck = Deck(
            name: "Mixed Variants",
            cards: [
                DeckCard(
                    variantID: regularVariant.id,
                    functionalCardID: regularVariant.identity.functionalCardID,
                    deckLimitID: regularVariant.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 2
                ),
                DeckCard(
                    variantID: fullArtVariant.id,
                    functionalCardID: fullArtVariant.identity.functionalCardID,
                    deckLimitID: fullArtVariant.identity.deckLimitID,
                    section: .pokemon,
                    quantity: 2
                )
            ]
        )

        let ownerships = [
            CardOwnership(variantID: regularVariant.id, copiesCount: 1),
            CardOwnership(variantID: fullArtVariant.id, copiesCount: 2)
        ]

        let cardsByVariantID: [String: PokemonCard] = [
            regularVariant.id: regularVariant,
            fullArtVariant.id: fullArtVariant
        ]

        let analysis = sut.execute(
            deck: deck,
            ownerships: ownerships,
            cardsByVariantID: cardsByVariantID
        )

        // 1 gap (deckLimitID "decklimit_dragapult-ex") - need 4, own 3 (1 regular + 2 fullart)
        XCTAssertEqual(analysis.gaps.count, 1)
        let gap = analysis.gaps.first
        XCTAssertEqual(gap?.required, 4)
        XCTAssertEqual(gap?.owned, 3)
        XCTAssertEqual(gap?.missing, 1)
        XCTAssertEqual(analysis.missingCount, 1)
        XCTAssertEqual(analysis.totalOwned, 3)
    }

    func test_execute_noOwnership_allCardsMissing() {
        let card = TestPokemonCardFactory.make(
            id: "sfa_92",
            name: "Dragapult ex",
            cardType: .pokemon,
            setCode: "SFA",
            collectorNumber: "92",
            functionalCardID: "functional_dragapult_ex",
            deckLimitID: "decklimit_dragapult-ex"
        )

        let deck = Deck(
            name: "No Cards",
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

        let analysis = sut.execute(
            deck: deck,
            ownerships: [],
            cardsByVariantID: [card.id: card]
        )

        XCTAssertEqual(analysis.missingCount, 1)
        XCTAssertEqual(analysis.totalOwned, 0)
        XCTAssertEqual(analysis.gaps.first?.missing, 4)
    }
}
