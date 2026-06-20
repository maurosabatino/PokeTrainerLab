import XCTest
@testable import PokeTrainerLabDomain

final class ExportDeckUseCaseTests: XCTestCase {
    private let useCase = ExportDeckUseCase()

    func test_rendersPTCGLFormat() {
        let pikachu = TestCardFactory.make(.init(
            id: "p1", name: "Pikachu", setCode: "pal", setAbbreviation: "PAL",
            collectorNumberFull: "001", collectorNumberNumerator: "001"
        ))
        let iono = TestCardFactory.make(.init(
            id: "t1", name: "Iono", cardType: .trainer, setCode: "pal", setAbbreviation: "PAL",
            collectorNumberFull: "185", collectorNumberNumerator: "185", trainerSubtype: .supporter
        ))
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "p1", functionalCardID: "fn", deckLimitID: pikachu.identity.deckLimitID,
                     section: .pokemon, quantity: 4),
            DeckCard(variantID: "t1", functionalCardID: "fn", deckLimitID: iono.identity.deckLimitID,
                     section: .trainer, quantity: 4)
        ])
        let text = useCase.execute(deck: deck, cardsByVariantID: ["p1": pikachu, "t1": iono])
        XCTAssertTrue(text.contains("Pokémon: 4"))
        XCTAssertTrue(text.contains("4 Pikachu PAL 001"))
        XCTAssertTrue(text.contains("4 Iono PAL 185"))
    }

    func test_emptyDeck_returnsHeaderOnly() {
        let text = useCase.execute(deck: Deck(name: "Empty", cards: []), cardsByVariantID: [:])
        XCTAssertTrue(text.contains("Pokémon: 0"))
        XCTAssertTrue(text.contains("Trainer: 0"))
        XCTAssertTrue(text.contains("Energia: 0"))
    }

    func test_unresolvedDeckCard_fallsBackToVariantID() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "ghost-id", functionalCardID: "fn", deckLimitID: "dl",
                     section: .pokemon, quantity: 2)
        ])
        let text = useCase.execute(deck: deck, cardsByVariantID: [:])
        XCTAssertTrue(text.contains("2 ghost-id"))
    }
}
