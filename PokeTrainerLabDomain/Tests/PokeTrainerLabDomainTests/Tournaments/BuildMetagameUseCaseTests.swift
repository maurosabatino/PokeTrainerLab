import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class BuildMetagameUseCaseTests: XCTestCase {
    func testUsesAllPlayersForSharesAndCountsUnknownMatchupsSeparately() throws {
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        let event = Tournament(id: "one", name: "League Cup", date: when, players: 4)
        let snapshot = BuildMetagameUseCase().execute(samples: [(event, [
            standing(id: "a", deck: "dragapult", name: "Dragapult", record: MatchStatistics(wins: 4, losses: 1)),
            standing(id: "b", deck: "dragapult", name: "Dragapult", record: MatchStatistics(losses: 2, ties: 1)),
            standing(id: "c", deck: "gardevoir", name: "Gardevoir", record: nil),
            standing(id: "d", deck: nil, name: nil, record: MatchStatistics(losses: 3))
        ])], requestedEvents: 2)

        XCTAssertEqual(snapshot.players, 4)
        XCTAssertEqual(snapshot.eventCount, 1)
        XCTAssertEqual(snapshot.requestedEvents, 2)
        XCTAssertEqual(snapshot.dateRange, when...when)
        let dragapult = try XCTUnwrap(snapshot.archetypes.first)
        XCTAssertEqual(dragapult.name, "Dragapult")
        XCTAssertEqual(snapshot.share(players: dragapult.players), 0.5)
        XCTAssertEqual(try XCTUnwrap(dragapult.winRate), 4.5 / 8, accuracy: 0.0001)
        XCTAssertNil(snapshot.archetypes.last?.winRate)

        let matchup = MatchupEntry(
            deckID: UUID(), opponentArchetype: DeckArchetype(name: " DRAGAPULT "), assessment: .unfavored
        )
        XCTAssertEqual(snapshot.comparison(entries: [matchup]), [.unfavored: 2])
    }

    private func standing(id: String, deck: String?, name: String?, record: MatchStatistics?) -> TournamentStanding {
        TournamentStanding(id: id, playerName: id, placing: 1, archetypeID: deck, archetypeName: name, record: record)
    }
}
