import Foundation
import Testing
@testable import PokeTrainerLabDomain

/// Synthetic logs only (see ParseMatchLogUseCaseTests): invented following
/// the public English export phrasing, pending real anonymized fixtures.
@Suite(.serialized)
final class ComputeConsistencyAnalyticsUseCaseTests {
    private func match(outcome: MatchOutcome, log: String?) -> MatchRecord {
        MatchRecord(
            deckID: UUID(), opponentArchetype: DeckArchetype(name: "Charizard ex"),
            outcome: outcome, battleLog: log
        )
    }

    @Test
    func testAggregatesCarryDenominatorsAndCountExcludedMatches() {
        let secondLog = """
        Setup
        Sam chose heads for the opening coin flip.
        Sam won the coin toss.
        Sam decided to go second.
        Alex drew 7 cards for the opening hand.
        - 7 drawn cards.
          • Dreepy, Iono, Switch, Rare Candy, Ultra Ball, Nest Ball, Boss's Orders
        Sam drew 7 cards for the opening hand.
        - 7 drawn cards.
        Alex took a mulligan.
        - Cards revealed from Mulligan 1
          • Iono, Switch, Rare Candy, Ultra Ball, Nest Ball, Boss's Orders, Arven
        Alex played Dreepy to the Active Spot.
        Sam played Charmander to the Active Spot.
        Sam played Charmander to the Bench.
        Turn # 1 - Alex's Turn
        Alex played Nest Ball.
        Turn # 1 - Sam's Turn
        Sam took a Prize card.
        You conceded. Sam wins.
        """
        let matches = [
            match(outcome: .win, log: ParseMatchLogUseCaseTests.syntheticLog),
            match(outcome: .loss, log: secondLog),
            match(outcome: .win, log: nil),
            match(outcome: .loss, log: "Turno 1 — Alex\nAlex gioca una carta.")
        ]

        let analytics = ComputeConsistencyAnalyticsUseCase().execute(matches: matches)

        #expect((analytics.analyzedMatches) == 2)
        #expect((analytics.excludedMatches) == 2)
        #expect((analytics.record) == MatchStatistics(wins: 1, losses: 1))
        #expect((analytics.mulliganRate) == RateMetric(numerator: 1, denominator: 2))
        #expect((analytics.averageMulligans.value) == 0.5)
        #expect((analytics.benchSetupRate) == RateMetric(numerator: 1, denominator: 2))
        #expect((analytics.loneActiveRate) == RateMetric(numerator: 1, denominator: 2))
        #expect((analytics.averageBenchAtSetup.value) == 0.5)
        #expect((analytics.wentFirstRate) == RateMetric(numerator: 1, denominator: 2))
        // Sam took the first Prize in both games (turn 2 going first, then
        // turn 1), so the user never did.
        #expect((analytics.firstPrizeRate) == RateMetric(numerator: 0, denominator: 2))
        #expect((analytics.averageFirstPrizeTurn.value) == 2)
        #expect((analytics.averagePrizesTaken.value) == 2)
        #expect((analytics.averagePrizesConceded.value) == 1)
        #expect((analytics.openingActive.first?.pokemon) == "Dreepy")
        #expect((analytics.openingActive.first?.statistics) == MatchStatistics(wins: 1, losses: 1))
    }

    @Test
    func testNoLogsProducesEmptyAnalyticsWithoutInventedRates() {
        let analytics = ComputeConsistencyAnalyticsUseCase()
            .execute(matches: [match(outcome: .win, log: nil)])

        #expect((analytics.analyzedMatches) == 0)
        #expect((analytics.excludedMatches) == 1)
        #expect((analytics.mulliganRate.value) == nil)
        #expect((analytics.averagePrizesTaken.value) == nil)
        #expect(analytics.openingActive.isEmpty)
    }
}
