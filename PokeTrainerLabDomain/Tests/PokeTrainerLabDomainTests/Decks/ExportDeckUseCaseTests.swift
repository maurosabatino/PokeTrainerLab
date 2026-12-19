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
        XCTAssertTrue(text.contains("Energy: 0"))
    }

    func test_unresolvedDeckCard_fallsBackToVariantID() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "ghost-id", functionalCardID: "fn", deckLimitID: "dl",
                     section: .pokemon, quantity: 2)
        ])
        let text = useCase.execute(deck: deck, cardsByVariantID: [:])
        XCTAssertTrue(text.contains("2 ghost-id"))
    }

    func test_usesSetAbbreviationNotInternalSetCode() {
        let dreepy = TestCardFactory.make(.init(
            id: "sv06-128", name: "Dreepy", setCode: "sv06", setAbbreviation: "TWM",
            collectorNumberFull: "128/167", collectorNumberNumerator: "128"
        ))
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "sv06-128", functionalCardID: "fn", deckLimitID: dreepy.identity.deckLimitID,
                     section: .pokemon, quantity: 4)
        ])
        let text = useCase.execute(deck: deck, cardsByVariantID: ["sv06-128": dreepy])
        XCTAssertTrue(text.contains("4 Dreepy TWM 128"))
        XCTAssertFalse(text.contains("SV06"))
    }

    func test_ptcglFormat_sectionsAndTotalFooter() {
        let deck = sampleDeck()
        let text = useCase.execute(deck: deck.deck, cardsByVariantID: deck.cards, format: .ptcgl)
        XCTAssertTrue(text.contains("Pokémon: 4\n4 Pikachu PAL 001"))
        XCTAssertTrue(text.contains("Trainer: 4\n4 Iono PAL 185"))
        XCTAssertTrue(text.contains("Energy: 0"))
        XCTAssertTrue(text.hasSuffix("Total Cards: 8"))
    }

    func test_limitlessFormat_hasNoTotalFooterAndRoundTripsThroughImportParser() {
        let deck = sampleDeck()
        let text = useCase.execute(deck: deck.deck, cardsByVariantID: deck.cards, format: .limitless)
        XCTAssertFalse(text.contains("Total Cards"))
        let parsed = ParseDeckImportUseCase().execute(text: text)
        XCTAssertEqual(parsed.lines.count, 2)
        XCTAssertEqual(parsed.lines.first?.setCode, "PAL")
        XCTAssertEqual(parsed.lines.first?.section, .pokemon)
        XCTAssertEqual(parsed.lines.last?.section, .trainer)
        XCTAssertTrue(parsed.ignoredLines.isEmpty)
    }

    private func sampleDeck() -> (deck: Deck, cards: [String: PokemonCard]) {
        let pikachu = TestCardFactory.make(.init(
            id: "p1", name: "Pikachu", setCode: "sv02", setAbbreviation: "PAL",
            collectorNumberFull: "001", collectorNumberNumerator: "001"
        ))
        let iono = TestCardFactory.make(.init(
            id: "t1", name: "Iono", cardType: .trainer, setCode: "sv02", setAbbreviation: "PAL",
            collectorNumberFull: "185", collectorNumberNumerator: "185", trainerSubtype: .supporter
        ))
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "p1", functionalCardID: "fn", deckLimitID: pikachu.identity.deckLimitID,
                     section: .pokemon, quantity: 4),
            DeckCard(variantID: "t1", functionalCardID: "fn", deckLimitID: iono.identity.deckLimitID,
                     section: .trainer, quantity: 4)
        ])
        return (deck, ["p1": pikachu, "t1": iono])
    }
}

extension ExportDeckUseCaseTests {
    func test_extremeQuantities_saturateSectionAndTotal() {
        func row(_ variantID: String) -> DeckCard {
            DeckCard(
                variantID: variantID, functionalCardID: "fn", deckLimitID: variantID,
                section: .pokemon, quantity: Int.max
            )
        }
        let text = ExportDeckUseCase().execute(
            deck: Deck(name: "Hostile", cards: [row("a"), row("b")]),
            cardsByVariantID: [:]
        )
        XCTAssertTrue(text.contains("Pokémon: \(Int.max)"))
        XCTAssertTrue(text.hasSuffix("Total Cards: \(Int.max)"))
    }
}
