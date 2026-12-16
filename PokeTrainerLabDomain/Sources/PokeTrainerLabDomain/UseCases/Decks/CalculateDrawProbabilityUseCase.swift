import Foundation

/// Hypergeometric probability of having at least one copy of a card among
/// the cards seen so far (opening hand plus draws), with no replacement.
///
/// Computed as the complement of seeing zero copies, as an iterative
/// product of conditional probabilities:
/// `P(none) = product over i in 0..<cardsSeen of (deckSize - copies - i) / (deckSize - i)`.
/// Every factor is in `[0, 1]`, so there is no factorial overflow and the
/// result stays numerically stable for a 60-card deck. No external
/// dependencies. Invalid inputs are clamped instead of trapping: a deck or
/// copy count at or below zero, or zero cards seen, yields `0`.
public struct CalculateDrawProbabilityUseCase: Sendable {
    public static let openingHandSize = 7
    public static let defaultThroughTurn = 5

    public init() {}

    /// Probability of at least one copy among `cardsSeen` cards drawn
    /// without replacement from a deck of `deckSize` holding `copies`.
    public func execute(deckSize: Int, copies: Int, cardsSeen: Int) -> Double {
        guard deckSize > 0, copies > 0, cardsSeen > 0 else { return 0 }
        let clampedCopies = min(copies, deckSize)
        let clampedSeen = min(cardsSeen, deckSize)
        // More cards seen than there are non-copies: a copy is guaranteed.
        guard clampedSeen <= deckSize - clampedCopies else { return 1 }

        var probabilityOfNone = 1.0
        for drawn in 0..<clampedSeen {
            let remainingNonCopies = Double(deckSize - clampedCopies - drawn)
            let remainingCards = Double(deckSize - drawn)
            probabilityOfNone *= remainingNonCopies / remainingCards
        }
        return min(max(1 - probabilityOfNone, 0), 1)
    }

    /// Cards seen by `turn` (1-based). The first player does not draw on
    /// turn 1; the second player draws every turn including the first.
    public func cardsSeen(turn: Int, goingFirst: Bool) -> Int {
        let clampedTurn = max(turn, 1)
        let draws = goingFirst ? clampedTurn - 1 : clampedTurn
        return Self.openingHandSize + draws
    }

    /// Copies of `deckLimitID` in the deck, summing equivalent printings
    /// exactly like deck validation and gap analysis do.
    public func copiesInDeck(_ deck: Deck, deckLimitID: String) -> Int {
        deck.cards
            .filter { $0.deckLimitID == deckLimitID }
            .reduce(0) { $0 + max($1.quantity, 0) }
    }

    public func openingHandProbability(deck: Deck, deckLimitID: String) -> Double {
        execute(
            deckSize: deck.totalCardsCount,
            copies: copiesInDeck(deck, deckLimitID: deckLimitID),
            cardsSeen: Self.openingHandSize
        )
    }

    public func probability(deck: Deck, deckLimitID: String, turn: Int, goingFirst: Bool) -> Double {
        execute(
            deckSize: deck.totalCardsCount,
            copies: copiesInDeck(deck, deckLimitID: deckLimitID),
            cardsSeen: cardsSeen(turn: turn, goingFirst: goingFirst)
        )
    }

    /// Opening-hand probability plus one row per turn, for both the
    /// going-first and going-second conventions.
    public func breakdown(
        deck: Deck,
        deckLimitID: String,
        throughTurn: Int = CalculateDrawProbabilityUseCase.defaultThroughTurn
    ) -> DrawProbabilityBreakdown {
        let copies = copiesInDeck(deck, deckLimitID: deckLimitID)
        let deckSize = deck.totalCardsCount
        let turns = (1...max(throughTurn, 1)).map { turn in
            TurnDrawProbability(
                turn: turn,
                cardsSeenGoingFirst: cardsSeen(turn: turn, goingFirst: true),
                probabilityGoingFirst: execute(
                    deckSize: deckSize,
                    copies: copies,
                    cardsSeen: cardsSeen(turn: turn, goingFirst: true)
                ),
                cardsSeenGoingSecond: cardsSeen(turn: turn, goingFirst: false),
                probabilityGoingSecond: execute(
                    deckSize: deckSize,
                    copies: copies,
                    cardsSeen: cardsSeen(turn: turn, goingFirst: false)
                )
            )
        }
        return DrawProbabilityBreakdown(
            deckLimitID: deckLimitID,
            copiesInDeck: copies,
            deckSize: deckSize,
            openingHandProbability: execute(
                deckSize: deckSize,
                copies: copies,
                cardsSeen: Self.openingHandSize
            ),
            turns: turns
        )
    }
}
