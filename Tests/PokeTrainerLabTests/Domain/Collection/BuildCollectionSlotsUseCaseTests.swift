import XCTest
@testable import PokeTrainerLab

final class BuildCollectionSlotsUseCaseTests: XCTestCase {
    func test_execute_groupsNormalAndReverseIntoSameCollectionSlot() {
        let sut = BuildCollectionSlotsUseCase()

        let normal = TestPokemonCardFactory.make(
            id: "sv8_32",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "32",
            functionalCardID: "tcgl_archetype_charcadet_32",
            deckLimitID: "decklimit_pokemon_charcadet_it-IT"
        )

        let reverse = TestPokemonCardFactory.make(
            id: "sv8_32_ph",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "32",
            functionalCardID: "tcgl_archetype_charcadet_32",
            deckLimitID: "decklimit_pokemon_charcadet_it-IT",
            foil: CardFoil(type: "FLAT_SILVER", mask: "REVERSE")
        )

        let slots = sut.execute(cards: [normal, reverse])

        XCTAssertEqual(slots.count, 1)
        XCTAssertEqual(slots.first?.variantsCount, 2)
        XCTAssertEqual(slots.first?.representativeCard.id, "sv8_32")
    }

    func test_execute_keepsDifferentCollectorNumbersAsDifferentCollectionSlots() {
        let sut = BuildCollectionSlotsUseCase()

        let charcadet32 = TestPokemonCardFactory.make(
            id: "sv8_32",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "32",
            functionalCardID: "tcgl_archetype_charcadet_32",
            deckLimitID: "decklimit_pokemon_charcadet_it-IT"
        )

        let charcadet33 = TestPokemonCardFactory.make(
            id: "sv8_33",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "33",
            functionalCardID: "tcgl_archetype_charcadet_33",
            deckLimitID: "decklimit_pokemon_charcadet_it-IT"
        )

        let slots = sut.execute(cards: [charcadet32, charcadet33])

        XCTAssertEqual(slots.count, 2)
    }

    func test_execute_keepsSameCollectorNumberButDifferentFunctionalCardsAsDifferentSlots() {
        let sut = BuildCollectionSlotsUseCase()

        let first = TestPokemonCardFactory.make(
            id: "x_1",
            name: "Example",
            cardType: .pokemon,
            setCode: "set",
            collectorNumber: "1",
            functionalCardID: "functional_a",
            deckLimitID: "decklimit_pokemon_example"
        )

        let second = TestPokemonCardFactory.make(
            id: "x_2",
            name: "Example",
            cardType: .pokemon,
            setCode: "set",
            collectorNumber: "1",
            functionalCardID: "functional_b",
            deckLimitID: "decklimit_pokemon_example"
        )

        let slots = sut.execute(cards: [first, second])

        XCTAssertEqual(slots.count, 2)
    }
}
