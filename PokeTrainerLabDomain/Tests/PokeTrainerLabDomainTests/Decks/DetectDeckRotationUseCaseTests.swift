import XCTest
@testable import PokeTrainerLabDomain

final class DetectDeckRotationUseCaseTests: XCTestCase {
    private let useCase = DetectDeckRotationUseCase()

    private func deckCard(_ card: PokemonCard, quantity: Int = 1) -> DeckCard {
        DeckCard(variantID: card.id, functionalCardID: card.identity.functionalCardID,
                 deckLimitID: card.identity.deckLimitID, section: .pokemon, quantity: quantity)
    }

    func test_flagsRotatedCard() {
        let old = TestCardFactory.make(.init(id: "o1", name: "Old", regulationMark: "E"))
        let deck = Deck(name: "X", cards: [deckCard(old, quantity: 4)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["o1": old])
        XCTAssertEqual(report.alerts.count, 1)
        XCTAssertEqual(report.alerts.first?.severity, .rotated)
        XCTAssertTrue(report.hasBlockingIssues)
    }

    func test_flagsRotatingSoonCardWhenMarkInRotatingSet() {
        let legal = TestCardFactory.make(.init(id: "h1", name: "Hcard", regulationMark: "H"))
        let deck = Deck(name: "X", cards: [deckCard(legal, quantity: 4)])
        let report = useCase.execute(
            deck: deck,
            cardsByVariantID: ["h1": legal],
            rotatingSoonMarks: ["H"]
        )
        XCTAssertEqual(report.alerts.first?.severity, .rotatingSoon)
        XCTAssertFalse(report.hasBlockingIssues)
        XCTAssertEqual(report.rotatingSoonCount, 1)
    }

    func test_basicEnergyExempt() {
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Energy", cardType: .energy, regulationMark: nil, energyKind: .basic
        ))
        let deck = Deck(name: "X", cards: [deckCard(energy, quantity: 4)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["e1": energy])
        XCTAssertTrue(report.alerts.isEmpty)
    }

    func test_nonStandardFormat_returnsEmptyReport() {
        let old = TestCardFactory.make(.init(id: "o1", name: "Old", regulationMark: "E"))
        let deck = Deck(name: "X", cards: [deckCard(old, quantity: 4)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["o1": old], format: .expanded)
        XCTAssertTrue(report.alerts.isEmpty)
    }

    func test_dedupedByDeckLimitID() {
        let cardA = TestCardFactory.make(.init(id: "a1", name: "Old", regulationMark: "E"))
        let cardB = TestCardFactory.make(.init(
            id: "a2", name: "Old", regulationMark: "E",
            foil: CardFoil(type: "reverse", mask: "reverse")
        ))
        let deck = Deck(name: "X", cards: [deckCard(cardA, quantity: 1), deckCard(cardB, quantity: 1)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["a1": cardA, "a2": cardB])
        // Same deckLimitID — single alert.
        XCTAssertEqual(report.alerts.count, 1)
    }
}
