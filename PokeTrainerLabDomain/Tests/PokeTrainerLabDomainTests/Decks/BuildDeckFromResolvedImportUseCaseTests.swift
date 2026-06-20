import XCTest
@testable import PokeTrainerLabDomain

final class BuildDeckFromResolvedImportUseCaseTests: XCTestCase {
    private let useCase = BuildDeckFromResolvedImportUseCase()

    func test_buildsDeckWithDeckCardsFromResolvedLines() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let resolved = DeckResolvedImportLine(
            importLine: DeckImportLine(quantity: 4, name: "Pikachu", setCode: "PAL",
                                       collectorNumber: "001", section: .pokemon),
            card: card
        )
        let deck = useCase.execute(name: "Test", resolvedLines: [resolved])
        XCTAssertEqual(deck.name, "Test")
        XCTAssertEqual(deck.cards.count, 1)
        XCTAssertEqual(deck.cards.first?.quantity, 4)
        XCTAssertEqual(deck.cards.first?.variantID, "p1")
        XCTAssertEqual(deck.cards.first?.section, .pokemon)
    }

    func test_unresolvedLinesArePreserved() {
        let unresolved = DeckImportLine(quantity: 2, name: "?", setCode: "X",
                                        collectorNumber: "?", section: .trainer)
        let deck = useCase.execute(name: "X", resolvedLines: [], unresolvedLines: [unresolved])
        XCTAssertEqual(deck.unresolvedImportLines, [unresolved])
    }
}
