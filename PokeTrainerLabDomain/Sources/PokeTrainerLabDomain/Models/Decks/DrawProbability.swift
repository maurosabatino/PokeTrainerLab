import Foundation

/// Probability of having seen at least one copy of a card by a given turn.
///
/// Turn convention (Pokémon TCG): the opening hand is 7 cards and the player
/// who goes first does not draw on their first turn, while the player who
/// goes second does. So by turn `N` the first player has seen
/// `7 + (N - 1)` cards and the second player `7 + N` cards. Prize cards,
/// mulligans and search/draw effects are intentionally not modelled.
public struct TurnDrawProbability: Sendable, Hashable, Identifiable {
    public let turn: Int
    public let cardsSeenGoingFirst: Int
    public let probabilityGoingFirst: Double
    public let cardsSeenGoingSecond: Int
    public let probabilityGoingSecond: Double

    public var id: Int { turn }

    public init(
        turn: Int,
        cardsSeenGoingFirst: Int,
        probabilityGoingFirst: Double,
        cardsSeenGoingSecond: Int,
        probabilityGoingSecond: Double
    ) {
        self.turn = turn
        self.cardsSeenGoingFirst = cardsSeenGoingFirst
        self.probabilityGoingFirst = probabilityGoingFirst
        self.cardsSeenGoingSecond = cardsSeenGoingSecond
        self.probabilityGoingSecond = probabilityGoingSecond
    }

    public func cardsSeen(goingFirst: Bool) -> Int {
        goingFirst ? cardsSeenGoingFirst : cardsSeenGoingSecond
    }

    public func probability(goingFirst: Bool) -> Double {
        goingFirst ? probabilityGoingFirst : probabilityGoingSecond
    }
}

/// Draw probabilities for one `deckLimitID` inside one deck.
public struct DrawProbabilityBreakdown: Sendable, Hashable {
    public let deckLimitID: String
    public let copiesInDeck: Int
    public let deckSize: Int
    public let openingHandProbability: Double
    public let turns: [TurnDrawProbability]

    public init(
        deckLimitID: String,
        copiesInDeck: Int,
        deckSize: Int,
        openingHandProbability: Double,
        turns: [TurnDrawProbability]
    ) {
        self.deckLimitID = deckLimitID
        self.copiesInDeck = copiesInDeck
        self.deckSize = deckSize
        self.openingHandProbability = openingHandProbability
        self.turns = turns
    }
}
