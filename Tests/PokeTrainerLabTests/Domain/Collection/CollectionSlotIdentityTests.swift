import XCTest
@testable import PokeTrainerLab

final class CollectionSlotIdentityTests: XCTestCase {
    func test_rawValue_combinesSetCollectorNumberAndFunctionalCardID() {
        let identity = CollectionSlotIdentity(
            setCode: "sv8",
            collectorNumber: "032/191",
            functionalCardID: "tcgl_archetype_charcadet"
        )

        XCTAssertEqual(
            identity.rawValue,
            "sv8_032/191_tcgl_archetype_charcadet"
        )
    }

    func test_cardCollectionSlot_exposesDerivedValues() {
        let card = TestPokemonCardFactory.make(
            id: "sv8_32",
            name: "Charcadet",
            cardType: .pokemon,
            setCode: "sv8",
            collectorNumber: "32",
            functionalCardID: "tcgl_archetype_charcadet",
            deckLimitID: "decklimit_pokemon_charcadet"
        )

        let slot = CardCollectionSlot(
            identity: CollectionSlotIdentity(
                setCode: "sv8",
                collectorNumber: "032/191",
                functionalCardID: "tcgl_archetype_charcadet"
            ),
            representativeCard: card,
            variants: [card, card]
        )

        XCTAssertEqual(slot.id, "sv8_032/191_tcgl_archetype_charcadet")
        XCTAssertEqual(slot.variantsCount, 2)
        XCTAssertTrue(slot.hasMultipleVariants)
    }
}
