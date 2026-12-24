import Foundation
import Testing
@testable import PokeTrainerLabDomain

/// Expected values verified independently with Python (`math.comb`):
/// `1 - C(deckSize - copies, cardsSeen) / C(deckSize, cardsSeen)`.
@Suite(.serialized)
final class CalculateDrawProbabilityUseCaseTests {
    private let useCase = CalculateDrawProbabilityUseCase()
    private let accuracy = 0.000_001

    @Test
    func test_fourCopiesInSixty_openingHand_isAboutFortyPercent() {
        let result = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 7)
        #expect(isApproximatelyEqual(result, 0.399_500, accuracy: accuracy))
    }

    @Test
    func test_oneCopyInSixty_openingHand_isSevenSixtieths() {
        let result = useCase.execute(deckSize: 60, copies: 1, cardsSeen: 7)
        #expect(isApproximatelyEqual(result, 7.0 / 60.0, accuracy: accuracy))
    }

    @Test
    func test_fourCopiesInSixty_tenCardsSeen() {
        let result = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 10)
        #expect(isApproximatelyEqual(result, 0.527_721, accuracy: accuracy))
    }

    @Test
    func test_twoCopiesInSixty_openingHand() {
        let result = useCase.execute(deckSize: 60, copies: 2, cardsSeen: 7)
        #expect(isApproximatelyEqual(result, 0.221_469, accuracy: accuracy))
    }

    @Test
    func test_zeroCopies_isZero() {
        #expect((useCase.execute(deckSize: 60, copies: 0, cardsSeen: 7)) == 0)
    }

    @Test
    func test_deckOfOnlyCopies_isOne() {
        #expect((useCase.execute(deckSize: 4, copies: 4, cardsSeen: 1)) == 1)
    }

    @Test
    func test_seenMoreThanNonCopies_isOne() {
        // 56 non-copies in a 60-card deck: seeing 57 cards guarantees a copy.
        #expect((useCase.execute(deckSize: 60, copies: 4, cardsSeen: 57)) == 1)
        #expect((useCase.execute(deckSize: 60, copies: 4, cardsSeen: 60)) == 1)
    }

    @Test
    func test_invalidInputs_areClampedWithoutCrashing() {
        #expect((useCase.execute(deckSize: 0, copies: 4, cardsSeen: 7)) == 0)
        #expect((useCase.execute(deckSize: -60, copies: 4, cardsSeen: 7)) == 0)
        #expect((useCase.execute(deckSize: 60, copies: -1, cardsSeen: 7)) == 0)
        #expect((useCase.execute(deckSize: 60, copies: 4, cardsSeen: 0)) == 0)
        #expect((useCase.execute(deckSize: 60, copies: 4, cardsSeen: -3)) == 0)
        // Copies above the deck size clamp to a deck of only copies.
        #expect((useCase.execute(deckSize: 60, copies: 99, cardsSeen: 7)) == 1)
        // Cards seen above the deck size clamp to the whole deck.
        #expect((useCase.execute(deckSize: 60, copies: 4, cardsSeen: 99)) == 1)
    }

    @Test
    func test_probabilityGrowsWithCardsSeenAndCopies() {
        let opening = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 7)
        let later = useCase.execute(deckSize: 60, copies: 4, cardsSeen: 13)
        let fewerCopies = useCase.execute(deckSize: 60, copies: 3, cardsSeen: 7)
        #expect(opening < later)
        #expect(fewerCopies < opening)
    }

    @Test
    func test_cardsSeen_firstPlayerDoesNotDrawOnTurnOne() {
        #expect((useCase.cardsSeen(turn: 1, goingFirst: true)) == 7)
        #expect((useCase.cardsSeen(turn: 2, goingFirst: true)) == 8)
        #expect((useCase.cardsSeen(turn: 1, goingFirst: false)) == 8)
        #expect((useCase.cardsSeen(turn: 3, goingFirst: false)) == 10)
        #expect((useCase.cardsSeen(turn: 0, goingFirst: true)) == 7)
    }

    @Test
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
        #expect((breakdown.copiesInDeck) == 4)
        #expect((breakdown.deckSize) == 60)
        #expect(isApproximatelyEqual(breakdown.openingHandProbability, 0.399_500, accuracy: accuracy))
        #expect((breakdown.turns.count) == 3)
        // Turn 1 going first is still the 7-card opening hand.
        #expect(isApproximatelyEqual(breakdown.turns[0].probabilityGoingFirst, 0.399_500, accuracy: accuracy))
        // Turn 1 going second has seen 8 cards.
        #expect(isApproximatelyEqual(breakdown.turns[0].probabilityGoingSecond, 0.444_820, accuracy: accuracy))
        // Turn 3 going second has seen 10 cards.
        #expect(isApproximatelyEqual(breakdown.turns[2].probabilityGoingSecond, 0.527_721, accuracy: accuracy))
    }

    @Test
    func test_breakdown_cardNotInDeck_isZeroEverywhere() {
        let deck = Deck(name: "X", cards: [
            DeckCard(variantID: "b1", functionalCardID: "fn", deckLimitID: "energy",
                     section: .energy, quantity: 60)
        ])
        let breakdown = useCase.breakdown(deck: deck, deckLimitID: "missing")
        #expect((breakdown.copiesInDeck) == 0)
        #expect((breakdown.openingHandProbability) == 0)
        #expect(breakdown.turns.allSatisfy { $0.probabilityGoingFirst == 0 })
    }
}
