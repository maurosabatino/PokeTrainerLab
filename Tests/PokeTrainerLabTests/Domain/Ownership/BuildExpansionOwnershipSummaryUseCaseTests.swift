import XCTest
@testable import PokeTrainerLab

final class BuildExpansionOwnershipSummaryUseCaseTests: XCTestCase {
    func test_execute_countsRegularSlotsAndMasterVariantsOwned() {
        let sut = BuildExpansionOwnershipSummaryUseCase()

        let set = CardSet(
            id: "me3_it-IT",
            code: "me3",
            name: "Megaevoluzione",
            abbreviation: "MEG",
            language: CardLanguage(identifier: "it-IT"),
            recordsCount: 3,
            resourcePath: "v0.1.9.12/me3.it-IT.json",
            hash: "hash",
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )

        let normal = TestPokemonCardFactory.make(
            id: "me3_1",
            name: "Bulbasaur",
            cardType: .pokemon,
            setCode: "me3",
            collectorNumber: "1",
            functionalCardID: "functional_bulbasaur",
            deckLimitID: "decklimit_bulbasaur"
        )

        let reverse = TestPokemonCardFactory.make(
            id: "me3_1_reverse",
            name: "Bulbasaur",
            cardType: .pokemon,
            setCode: "me3",
            collectorNumber: "1",
            functionalCardID: "functional_bulbasaur",
            deckLimitID: "decklimit_bulbasaur",
            foil: CardFoil(
                type: "FLAT_SILVER",
                mask: "REVERSE"
            )
        )

        let ivysaur = TestPokemonCardFactory.make(
            id: "me3_2",
            name: "Ivysaur",
            cardType: .pokemon,
            setCode: "me3",
            collectorNumber: "2",
            functionalCardID: "functional_ivysaur",
            deckLimitID: "decklimit_ivysaur"
        )

        let metadata = ExpansionComputedMetadata(
            setID: set.id,
            setHash: set.hash,
            regularSlotsCount: 2,
            masterVariantsCount: 3,
            releaseDate: nil
        )

        let summary = sut.execute(
            set: set,
            cards: [
                normal,
                reverse,
                ivysaur
            ],
            metadata: metadata,
            ownerships: [
                CardOwnership(
                    variantID: normal.identity.variantID,
                    copiesCount: 1
                ),
                CardOwnership(
                    variantID: reverse.identity.variantID,
                    copiesCount: 1
                )
            ]
        )

        XCTAssertEqual(summary.setID, set.id)
        XCTAssertEqual(summary.ownedRegularSlotsCount, 1)
        XCTAssertEqual(summary.totalRegularSlotsCount, 2)
        XCTAssertEqual(summary.ownedMasterVariantsCount, 2)
        XCTAssertEqual(summary.totalMasterVariantsCount, 3)
        XCTAssertEqual(summary.regularCompletionRatio, 0.5)
        XCTAssertEqual(summary.masterCompletionRatio, 2.0 / 3.0)
    }
}
