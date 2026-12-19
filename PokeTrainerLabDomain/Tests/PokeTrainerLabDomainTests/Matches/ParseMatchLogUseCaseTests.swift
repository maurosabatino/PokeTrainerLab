import XCTest
@testable import PokeTrainerLabDomain

final class ParseMatchLogUseCaseTests: XCTestCase {
    func testEnglishExportPreservesSetupActionsAndBothSidesOfEachTurn() {
        let log = """
        Setup
        Alex chose heads.

        Turn # 1 - Alex's Turn
        Alex played Dreepy.
        Turn # 1 - Sam’s Turn
        Sam played Nest Ball.
          • A card was revealed.
        Turn # 2 - Alex's Turn
        Alex took a Prize card.
        """

        let parsed = ParseMatchLogUseCase().execute(log)

        XCTAssertEqual(parsed.setup, ["Alex chose heads."])
        XCTAssertEqual(parsed.turns.map(\.number), [1, 1, 2])
        XCTAssertEqual(parsed.turns.map(\.player), ["Alex", "Sam", "Alex"])
        XCTAssertEqual(parsed.turns[1].actions, ["Sam played Nest Ball.", "• A card was revealed."])
        XCTAssertEqual(parsed.turns[2].actions, ["Alex took a Prize card."])
    }

    func testModernEnglishHeaderAndPrizeEvents() {
        let parsed = ParseMatchLogUseCase().execute("""
        Alex's Turn (Turn 13)
        Alex took 2 Prize cards.
        Sam’s Turn (Turn 14)
        Sam took a Prize card.
        """)
        XCTAssertEqual(parsed.turns.map(\.number), [13, 14])
        XCTAssertEqual(parsed.turns.map(\.prizesTaken), [2, 1])
    }

    func testUnrecognizedExportIsPreservedForPlainTextReview() {
        let parsed = ParseMatchLogUseCase().execute("Turno 1 — Alex\r\nAlex gioca una carta.")
        XCTAssertTrue(parsed.turns.isEmpty)
        XCTAssertEqual(parsed.setup, ["Turno 1 — Alex", "Alex gioca una carta."])
    }
}

/// Synthetic fixtures: real exported logs were not available, so these logs
/// are invented following the public English export phrasing. They must be
/// replaced or extended with real anonymized logs when Mauro provides them.
extension ParseMatchLogUseCaseTests {
    static let syntheticLog = """
    Setup
    Alex chose heads for the opening coin flip.
    Alex won the coin toss.
    Alex decided to go second.
    Alex drew 7 cards for the opening hand.
    - 7 drawn cards.
      • Dreepy, Nest Ball, Buddy-Buddy Poffin, Rare Candy, Dragapult ex, Basic Psychic Energy, Iono
    Sam drew 7 cards for the opening hand.
    - 7 drawn cards.
    Sam took a mulligan.
    - Cards revealed from Mulligan 1
      • Boss's Orders, Ultra Ball, Rare Candy, Iono, Switch, Basic Fire Energy, Professor's Research
    Alex drew 1 more card because Sam took at least 1 mulligan.
    - Alex drew Drakloak.
    Alex played Dreepy to the Active Spot.
    Alex played Dreepy to the Bench.
    Sam played Charmander to the Active Spot.
    Turn # 1 - Sam's Turn
    Sam attached Basic Fire Energy to Charmander in the Active Spot.
    Sam played Nest Ball.
    Turn # 1 - Alex's Turn
    Alex played Buddy-Buddy Poffin.
    Alex evolved Dreepy to Drakloak on the Bench.
    Turn # 2 - Sam's Turn
    Sam took a Prize card.
    Turn # 2 - Alex's Turn
    Alex took 2 Prize cards.
    Turn # 3 - Alex's Turn
    Alex took 2 Prize cards.
    Sam conceded. Alex wins.
    """

    func testSetupMetricsAreExtractedPerPlayer() {
        let analysis = ParseMatchLogUseCase().execute(Self.syntheticLog).analysis

        XCTAssertTrue(analysis.hasSetup)
        XCTAssertTrue(analysis.hasResult)
        XCTAssertFalse(analysis.isTruncated)
        XCTAssertEqual(analysis.userPlayer, "Alex")
        XCTAssertEqual(analysis.opponentSummary?.player, "Sam")
        XCTAssertEqual(analysis.winner, "Alex")
        XCTAssertEqual(analysis.outcomeForUser, .win)

        let user = analysis.userSummary
        XCTAssertEqual(user?.setup.activePokemon, "Dreepy")
        XCTAssertEqual(user?.setup.benchPokemon, ["Dreepy"])
        XCTAssertEqual(user?.setup.mulligans, 0)
        XCTAssertEqual(user?.setup.openingHand?.count, 7)
        XCTAssertEqual(user?.wentFirst, false)
        XCTAssertEqual(user?.turnsPlayed, 3)
        XCTAssertEqual(user?.prizesTaken, 4)
        XCTAssertEqual(user?.firstPrizeTurn, 2)
        XCTAssertEqual(
            user?.cardsPlayed,
            ["Dreepy", "Buddy-Buddy Poffin", "Drakloak"]
        )

        let opponent = analysis.opponentSummary
        XCTAssertEqual(opponent?.setup.activePokemon, "Charmander")
        XCTAssertEqual(opponent?.setup.benchPokemon, [])
        XCTAssertEqual(opponent?.setup.mulligans, 1)
        XCTAssertNil(opponent?.setup.openingHand)
        XCTAssertEqual(opponent?.wentFirst, true)
        XCTAssertEqual(opponent?.prizesTaken, 1)
        XCTAssertEqual(opponent?.firstPrizeTurn, 2)
    }

    func testBareTurnHeadersAndConcession() {
        let parsed = ParseMatchLogUseCase().execute("""
        Setup
        Alex chose tails for the opening coin flip.
        Sam won the coin toss.
        Sam decided to go first.
        Alex drew 7 cards for the opening hand.
        - 7 drawn cards.
          • Dreepy, Nest Ball, Iono, Switch, Rare Candy, Ultra Ball, Boss's Orders
        Sam drew 7 cards for the opening hand.
        - 7 drawn cards.
        Alex played Dreepy to the Active Spot.
        Sam played Charmander to the Active Spot.
        Sam's Turn
        Sam played Nest Ball.
        Alex's Turn
        Alex played Iono.
        Sam's Turn
        You conceded. Sam wins.
        """)

        XCTAssertEqual(parsed.turns.map(\.number), [1, 1, 2])
        XCTAssertEqual(parsed.turns.map(\.hasExplicitNumber), [false, false, false])
        XCTAssertEqual(parsed.analysis.outcomeForUser, .loss)
        XCTAssertEqual(parsed.analysis.winner, "Sam")
        XCTAssertEqual(parsed.analysis.userSummary?.wentFirst, false)
        XCTAssertNil(parsed.analysis.userSummary?.firstPrizeTurn)
    }

    func testTruncatedLogDeclaresMissingSetupAndResult() {
        let analysis = ParseMatchLogUseCase().execute("""
        Turn # 4 - Alex's Turn
        Alex played Nest Ball.
        Something entirely unknown happened here.
        """).analysis

        XCTAssertFalse(analysis.hasSetup)
        XCTAssertFalse(analysis.hasResult)
        XCTAssertTrue(analysis.isTruncated)
        XCTAssertNil(analysis.userPlayer)
        XCTAssertNil(analysis.outcomeForUser)
        XCTAssertNil(analysis.players.first?.wentFirst)
        XCTAssertEqual(analysis.unrecognizedLineCount, 1)
    }

    func testLogHashIgnoresWhitespaceAndCase() {
        let first = ParseMatchLogUseCase.logHash(for: "Setup\nAlex played Dreepy.\n")
        let second = ParseMatchLogUseCase.logHash(for: "  setup \n\nALEX   played Dreepy.  ")
        let different = ParseMatchLogUseCase.logHash(for: "Setup\nSam played Dreepy.")
        XCTAssertEqual(first, second)
        XCTAssertNotEqual(first, different)
    }

    func testVariantProposalRanksByPlayedCards() {
        let analysis = ParseMatchLogUseCase().execute(Self.syntheticLog).analysis
        let deckID = UUID()
        let compatible = DeckVariant(
            deckID: deckID, name: "v2",
            entries: [
                DeckVariantEntry(deckLimitID: "decklimit_pokemon_dreepy", quantity: 4),
                DeckVariantEntry(deckLimitID: "decklimit_trainer_buddy-buddy-poffin", quantity: 4),
                DeckVariantEntry(deckLimitID: "decklimit_pokemon_drakloak", quantity: 2)
            ],
            isCurrent: false
        )
        let incompatible = DeckVariant(
            deckID: deckID, name: "v1",
            entries: [DeckVariantEntry(deckLimitID: "decklimit_pokemon_dreepy", quantity: 4)],
            isCurrent: true
        )

        let candidates = ProposeVariantFromBattleLogUseCase()
            .execute(analysis: analysis, variants: [incompatible, compatible])

        XCTAssertEqual(candidates.first?.variantID, compatible.id)
        XCTAssertEqual(candidates.first?.unmatchedCards, [])
        XCTAssertEqual(candidates.last?.unmatchedCards, ["Buddy-Buddy Poffin", "Drakloak"])
    }
}

extension ParseMatchLogUseCaseTests {
    func testBattleLogIsCappedBeforeParsingAndHashing() {
        let atCap = String(repeating: "a", count: ParseMatchLogUseCase.maxCharacters)
        XCTAssertEqual(ParseMatchLogUseCase.capped(atCap + "extra").count, ParseMatchLogUseCase.maxCharacters)
        XCTAssertEqual(
            ParseMatchLogUseCase.logHash(for: atCap + "extra"),
            ParseMatchLogUseCase.logHash(for: atCap)
        )
        // A turn header past the cap is never parsed.
        let parsed = ParseMatchLogUseCase().execute(atCap + "\nTurn #1 - Alex's Turn")
        XCTAssertTrue(parsed.turns.isEmpty)
    }
}
