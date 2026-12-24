import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ExportShoppingListUseCaseTests {
    private let useCase = ExportShoppingListUseCase()

    @Test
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

        #expect(text == "3 Pikachu SV1 62")
    }

    @Test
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

        #expect((useCase.execute(shoppingList: list)) == "4 Pikachu")
    }

    @Test
    func test_whenListIsEmpty_thenTextIsEmpty() {
        #expect((useCase.execute(shoppingList: ShoppingList(items: []))) == "")
    }
}
