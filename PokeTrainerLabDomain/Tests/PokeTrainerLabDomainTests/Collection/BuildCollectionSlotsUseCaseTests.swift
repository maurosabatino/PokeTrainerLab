import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class BuildCollectionSlotsUseCaseTests {
    private let useCase = BuildCollectionSlotsUseCase()

    @Test
    func test_groupsVariantsBySlotIdentity() {
        let regular = TestCardFactory.make(.init(
            id: "v1", name: "Pika", setCode: "pal",
            collectorNumberFull: "001", collectorNumberNumerator: "001"
        ))
        let reverse = TestCardFactory.make(.init(
            id: "v2", name: "Pika", setCode: "pal",
            collectorNumberFull: "001", collectorNumberNumerator: "001",
            foil: CardFoil(type: "reverse", mask: "reverse")
        ))
        let slots = useCase.execute(cards: [reverse, regular])
        #expect((slots.count) == 1)
        #expect((slots.first?.variantsCount) == 2)
        // foil == nil → priority 0; reverse → 10. Regular non-foil wins the
        // representative slot (the "primary" tile in the UI).
        #expect((slots.first?.representativeCard.id) == "v1")
    }

    @Test
    func test_sortKeyOrdersByCollectorNumber() {
        let firstCard = TestCardFactory.make(.init(
            id: "v1", name: "A", setCode: "x",
            collectorNumberFull: "1", collectorNumberNumerator: "1", collectorNumberNumeric: 1
        ))
        let tenthCard = TestCardFactory.make(.init(
            id: "v2", name: "B", setCode: "x",
            collectorNumberFull: "10", collectorNumberNumerator: "10", collectorNumberNumeric: 10
        ))
        let slots = useCase.execute(cards: [tenthCard, firstCard])
        #expect((slots.map(\.representativeCard.id)) == ["v1", "v2"])
    }

    @Test
    func testNaturalCollectorOrderingWithMissingNumericMetadata() {
        let input = ["TG10", "10", "2", "TG2", "001", "SP"]
        let cards = input.map { number in TestCardFactory.make(.init(
            id: number, name: number, setCode: "example", collectorNumberFull: number,
            collectorNumberNumerator: number, collectorNumberNumeric: nil
        )) }
        #expect((useCase.execute(cards: cards).map(\.representativeCard.collectorNumber.numerator)) == ["001", "2", "10", "SP", "TG2", "TG10"])
    }

    @Test
    func test_emptyInput_returnsEmptyArray() {
        #expect((useCase.execute(cards: []).count) == 0)
    }
}
