import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class BuildMetagameUseCaseTests {
    @Test
    func testUsesAllPlayersForSharesAndCountsUnknownMatchupsSeparately() throws {
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        let event = Tournament(id: "one", name: "League Cup", date: when, players: 4)
        let snapshot = BuildMetagameUseCase().execute(samples: [(event, [
            standing(id: "a", deck: "dragapult", name: "Dragapult", record: MatchStatistics(wins: 4, losses: 1)),
            standing(id: "b", deck: "dragapult", name: "Dragapult", record: MatchStatistics(losses: 2, ties: 1)),
            standing(id: "c", deck: "gardevoir", name: "Gardevoir", record: nil),
            standing(id: "d", deck: nil, name: nil, record: MatchStatistics(losses: 3))
        ])], requestedEvents: 2)

        #expect((snapshot.players) == 4)
        #expect((snapshot.eventCount) == 1)
        #expect((snapshot.requestedEvents) == 2)
        #expect((snapshot.dateRange) == (when...when))
        let dragapult = try #require(snapshot.archetypes.first)
        #expect((dragapult.name) == "Dragapult")
        #expect((snapshot.share(players: dragapult.players)) == 0.5)
        #expect(isApproximatelyEqual(try #require(dragapult.winRate), 4.5 / 8, accuracy: 0.0001))
        #expect((snapshot.archetypes.last?.winRate) == nil)

        let matchup = MatchupEntry(
            deckID: UUID(), opponentArchetype: DeckArchetype(name: " DRAGAPULT "), assessment: .unfavored
        )
        #expect((snapshot.comparison(entries: [matchup])) == [.unfavored: 2])
    }

    private func standing(id: String, deck: String?, name: String?, record: MatchStatistics?) -> TournamentStanding {
        TournamentStanding(id: id, playerName: id, placing: 1, archetypeID: deck, archetypeName: name, record: record)
    }
}
