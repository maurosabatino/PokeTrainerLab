import XCTest
@testable import PokeTrainerLabDomain

final class ExportShoppingListUseCaseTests: XCTestCase {
    private let useCase = ExportShoppingListUseCase()

    func test_whenRepresentativePrintingKnown_thenLineHasSetAndNumber() {
        let pikachu = TestCardFactory.make(
            .init(id: "p1", name: "Pikachu", setCode: "sv1", collectorNumberNumerator: "62")
        )
        let list = ShoppingList(items: [
            ShoppingListItem(
                deckLimitID: pikachu.identity.deckLimitID,
                name: "Pikachu",
                required: 4,
                owned: 1,
                deckNames: ["A"]
            )
        ])

        let text = useCase.execute(
            shoppingList: list,
            representativeCardsByDeckLimitID: [pikachu.identity.deckLimitID: pikachu]
        )

        XCTAssertEqual(text, "3 Pikachu SV1 62")
    }

    func test_whenNoRepresentativePrinting_thenLineHasNameOnly() {
        let list = ShoppingList(items: [
            ShoppingListItem(
                deckLimitID: "deck_pikachu",
                name: "Pikachu",
                required: 4,
                owned: 0,
                deckNames: ["A"]
            )
        ])

        XCTAssertEqual(useCase.execute(shoppingList: list), "4 Pikachu")
    }

    func test_whenListIsEmpty_thenTextIsEmpty() {
        XCTAssertEqual(useCase.execute(shoppingList: ShoppingList(items: [])), "")
    }
}
