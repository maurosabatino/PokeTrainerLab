import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ExportDeckUseCaseTests {
    private let useCase = ExportDeckUseCase()

    @Test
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
        #expect(text.contains("Pokémon: 4"))
        #expect(text.contains("4 Pikachu PAL 001"))
        #expect(text.contains("4 Iono PAL 185"))
    }

    @Test
    func test_emptyDeck_returnsHeaderOnly() {
        let text = useCase.execute(deck: Deck(name: "Empty", cards: []), cardsByVariantID: [:])
        #expect(text.contains("Pokémon: 0"))
        #expect(text.contains("Trainer: 0"))
        #expect(text.contains("Energy: 0"))
    }

    @Test
    func test_unresolvedDeckCard_fallsBackToVariantID() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "ghost-id", functionalCardID: "fn", deckLimitID: "dl",
                     section: .pokemon, quantity: 2)
        ])
        let text = useCase.execute(deck: deck, cardsByVariantID: [:])
        #expect(text.contains("2 ghost-id"))
    }

    @Test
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
        #expect(text.contains("4 Dreepy TWM 128"))
        #expect(!(text.contains("SV06")))
    }

    @Test
    func test_ptcglFormat_sectionsAndTotalFooter() {
        let deck = sampleDeck()
        let text = useCase.execute(deck: deck.deck, cardsByVariantID: deck.cards, format: .ptcgl)
        #expect(text.contains("Pokémon: 4\n4 Pikachu PAL 001"))
        #expect(text.contains("Trainer: 4\n4 Iono PAL 185"))
        #expect(text.contains("Energy: 0"))
        #expect(text.hasSuffix("Total Cards: 8"))
    }

    @Test
    func test_limitlessFormat_hasNoTotalFooterAndRoundTripsThroughImportParser() {
        let deck = sampleDeck()
        let text = useCase.execute(deck: deck.deck, cardsByVariantID: deck.cards, format: .limitless)
        #expect(!(text.contains("Total Cards")))
        let parsed = ParseDeckImportUseCase().execute(text: text)
        #expect((parsed.lines.count) == 2)
        #expect((parsed.lines.first?.setCode) == "PAL")
        #expect((parsed.lines.first?.section) == .pokemon)
        #expect((parsed.lines.last?.section) == .trainer)
        #expect(parsed.ignoredLines.isEmpty)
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
    @Test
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
        #expect(text.contains("Pokémon: \(Int.max)"))
        #expect(text.hasSuffix("Total Cards: \(Int.max)"))
    }
}
