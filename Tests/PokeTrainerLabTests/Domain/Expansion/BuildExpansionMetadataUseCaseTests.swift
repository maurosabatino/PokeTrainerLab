import XCTest
@testable import PokeTrainerLab

final class BuildExpansionMetadataUseCaseTests: XCTestCase {
    func test_execute_countsRegularSlotsAndMasterVariants() {
        let sut = BuildExpansionMetadataUseCase()

        let set = CardSet(
            id: "sv8_it-IT",
            code: "sv8",
            name: "Scintille Folgoranti",
            abbreviation: "SSP",
            language: CardLanguage(identifier: "it-IT"),
            recordsCount: 4,
            resourcePath: "v0.1.9.12/sv8.it-IT.json",
            hash: "hash",
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )

        let normal = TestPokemonCardFactory.make(
            id: "sv8_32",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "32",
            functionalCardID: "tcgl_archetype_charcadet_32",
            deckLimitID: "decklimit_pokemon_charcadet"
        )

        let reverse = TestPokemonCardFactory.make(
            id: "sv8_32_ph",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "32",
            functionalCardID: "tcgl_archetype_charcadet_32",
            deckLimitID: "decklimit_pokemon_charcadet",
            foil: CardFoil(
                type: "FLAT_SILVER",
                mask: "REVERSE"
            )
        )

        let differentCollectorNumber = TestPokemonCardFactory.make(
            id: "sv8_33",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "33",
            functionalCardID: "tcgl_archetype_charcadet_33",
            deckLimitID: "decklimit_pokemon_charcadet"
        )

        let metadata = sut.execute(
            set: set,
            cards: [
                normal,
                reverse,
                differentCollectorNumber
            ]
        )

        XCTAssertEqual(metadata.setID, "sv8_it-IT")
        XCTAssertEqual(metadata.regularSlotsCount, 2)
        XCTAssertEqual(metadata.masterVariantsCount, 3)
        XCTAssertNil(metadata.releaseDate)
        XCTAssertEqual(metadata.setHash, "hash")
    }

    func test_execute_countsSameCollectorNumberWithDifferentFunctionalCardsAsDifferentSlots() {
        let sut = BuildExpansionMetadataUseCase()

        let set = CardSet(
            id: "example_it-IT",
            code: "example",
            name: "Example",
            abbreviation: "EXP",
            language: CardLanguage(identifier: "it-IT"),
            recordsCount: 2,
            resourcePath: "v0.1.9.12/example.it-IT.json",
            hash: "hash",
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )

        let first = TestPokemonCardFactory.make(
            id: "example_1_a",
            name: "Example",
            cardType: .pokemon,
            setCode: "example",
            collectorNumber: "1",
            functionalCardID: "functional_a",
            deckLimitID: "decklimit_example"
        )

        let second = TestPokemonCardFactory.make(
            id: "example_1_b",
            name: "Example",
            cardType: .pokemon,
            setCode: "example",
            collectorNumber: "1",
            functionalCardID: "functional_b",
            deckLimitID: "decklimit_example"
        )

        let metadata = sut.execute(
            set: set,
            cards: [
                first,
                second
            ]
        )

        XCTAssertEqual(metadata.regularSlotsCount, 2)
        XCTAssertEqual(metadata.masterVariantsCount, 2)
        XCTAssertEqual(metadata.setHash, "hash")
    }
}
