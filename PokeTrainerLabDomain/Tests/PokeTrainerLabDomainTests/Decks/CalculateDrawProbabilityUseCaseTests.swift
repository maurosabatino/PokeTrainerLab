import XCTest
@testable import PokeTrainerLabDomain

/// Expected values verified independently with Python (`math.comb`):
/// `1 - C(deckSize - copies, cardsSeen) / C(deckSize, cardsSeen)`.
final class CalculateDrawProbabilityUseCaseTests: XCTestCase {
    private let useCase = CalculateDrawProbabilityUseCase()
    private let accuracy = 0.000_001

    func test_fourCopiesInSixty_openingHand_isAboutFortyPercent() {
        let result = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 7)
        XCTAssertEqual(result, 0.399_500, accuracy: accuracy)
    }

    func test_oneCopyInSixty_openingHand_isSevenSixtieths() {
        let result = useCase.execute(deckSize: 60, copies: 1, cardsSeen: 7)
        XCTAssertEqual(result, 7.0 / 60.0, accuracy: accuracy)
    }

    func test_fourCopiesInSixty_tenCardsSeen() {
        let result = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 10)
        XCTAssertEqual(result, 0.527_721, accuracy: accuracy)
    }

    func test_twoCopiesInSixty_openingHand() {
        let result = useCase.execute(deckSize: 60, copies: 2, cardsSeen: 7)
        XCTAssertEqual(result, 0.221_469, accuracy: accuracy)
    }

    func test_zeroCopies_isZero() {
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: 0, cardsSeen: 7), 0)
    }

    func test_deckOfOnlyCopies_isOne() {
        XCTAssertEqual(useCase.execute(deckSize: 4, copies: 4, cardsSeen: 1), 1)
    }

    func test_seenMoreThanNonCopies_isOne() {
        // 56 non-copies in a 60-card deck: seeing 57 cards guarantees a copy.
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: 4, cardsSeen: 57), 1)
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: 4, cardsSeen: 60), 1)
    }

    func test_invalidInputs_areClampedWithoutCrashing() {
        XCTAssertEqual(useCase.execute(deckSize: 0, copies: 4, cardsSeen: 7), 0)
        XCTAssertEqual(useCase.execute(deckSize: -60, copies: 4, cardsSeen: 7), 0)
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: -1, cardsSeen: 7), 0)
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: 4, cardsSeen: 0), 0)
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: 4, cardsSeen: -3), 0)
        // Copies above the deck size clamp to a deck of only copies.
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: 99, cardsSeen: 7), 1)
        // Cards seen above the deck size clamp to the whole deck.
        XCTAssertEqual(useCase.execute(deckSize: 60, copies: 4, cardsSeen: 99), 1)
    }

    func test_probabilityGrowsWithCardsSeenAndCopies() {
        let opening = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 7)
        let later = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 13)
        let fewerCopies = useCase.execute(deckSize: 60, copies: 3, cardsSeen: 7)
        XCTAssertLessThan(opening, later)
        XCTAssertLessThan(fewerCopies, opening)
    }

    func test_cardsSeen_firstPlayerDoesNotDrawOnTurnOne() {
        XCTAssertEqual(useCase.cardsSeen(turn: 1, goingFirst: true), 7)
        XCTAssertEqual(useCase.cardsSeen(turn: 2, goingFirst: true), 8)
        XCTAssertEqual(useCase.cardsSeen(turn: 1, goingFirst: false), 8)
        XCTAssertEqual(useCase.cardsSeen(turn: 3, goingFirst: false), 10)
        XCTAssertEqual(useCase.cardsSeen(turn: 0, goingFirst: true), 7)
    }

    func test_breakdown_sumsEquivalentPrintingsByDeckLimitID() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "a1", functionalCardID: "fn", deckLimitID: "poffin",
                     section: .trainer, quantity: 2),
            DeckCard(variantID: "a2", functionalCardID: "fn", deckLimitID: "poffin",
                     section: .trainer, quantity: 2),
            DeckCard(variantID: "b1", functionalCardID: "fn", deckLimitID: "energy",
                     section: .energy, quantity: 56)
        ])
        let breakdown = useCase.breakdown(deck: deck, deckLimitID: "poffin", throughTurn: 3)
        XCTAssertEqual(breakdown.copiesInDeck, 4)
        XCTAssertEqual(breakdown.deckSize, 60)
        XCTAssertEqual(breakdown.openingHandProbability, 0.399_500, accuracy: accuracy)
        XCTAssertEqual(breakdown.turns.count, 3)
        // Turn 1 going first is still the 7-card opening hand.
        XCTAssertEqual(breakdown.turns[0].probabilityGoingFirst, 0.399_500, accuracy: accuracy)
        // Turn 1 going second has seen 8 cards.
        XCTAssertEqual(breakdown.turns[0].probabilityGoingSecond, 0.444_820, accuracy: accuracy)
        // Turn 3 going second has seen 10 cards.
        XCTAssertEqual(breakdown.turns[2].probabilityGoingSecond, 0.527_721, accuracy: accuracy)
    }

    func test_breakdown_cardNotInDeck_isZeroEverywhere() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "b1", functionalCardID: "fn", deckLimitID: "energy",
                     section: .energy, quantity: 60)
        ])
        let breakdown = useCase.breakdown(deck: deck, deckLimitID: "missing")
        XCTAssertEqual(breakdown.copiesInDeck, 0)
        XCTAssertEqual(breakdown.openingHandProbability, 0)
        XCTAssertTrue(breakdown.turns.allSatisfy { $0.probabilityGoingFirst == 0 })
    }
}
