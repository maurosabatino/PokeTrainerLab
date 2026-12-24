import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class BuildDeckFromResolvedImportUseCaseTests {
    private let useCase = BuildDeckFromResolvedImportUseCase()

    @Test
    func test_buildsDeckWithDeckCardsFromResolvedLines() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let resolved = DeckResolvedImportLine(
            importLine: DeckImportLine(quantity: 4, name: "Pikachu", setCode: "PAL",
                                       collectorNumber: "001", section: .pokemon),
            card: card
        )
        let deck = useCase.execute(name: "Test", resolvedLines: [resolved])
        #expect((deck.name) == "Test")
        #expect((deck.cards.count) == 1)
        #expect((deck.cards.first?.quantity) == 4)
        #expect((deck.cards.first?.variantID) == "p1")
        #expect((deck.cards.first?.section) == .pokemon)
    }

    @Test
    func test_unresolvedLinesArePreserved() {
        let unresolved = DeckImportLine(quantity: 2, name: "?", setCode: "X",
                                        collectorNumber: "?", section: .trainer)
        let deck = useCase.execute(name: "X", resolvedLines: [], unresolvedLines: [unresolved])
        #expect((deck.unresolvedImportLines) == [unresolved])
    }
}
