import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class HomeCompetitionOverviewViewModelTests {
    private struct MatchStub: MatchRecordRepository {
        let stored: [MatchRecord]

        func matches() async throws -> [MatchRecord] { stored }
        func match(id: MatchRecord.ID) async throws -> MatchRecord? { stored.first { $0.id == id } }
        func matches(deckID: Deck.ID) async throws -> [MatchRecord] { stored.filter { $0.deckID == deckID } }
        func matches(in dateRange: ClosedRange<Date>) async throws -> [MatchRecord] { stored }
        func save(_ match: MatchRecord) async throws {}
        func delete(id: MatchRecord.ID) async throws {}
    }

    private struct TournamentStub: TournamentRepository {
        let events: [Tournament]
        let standingsByEvent: [String: [TournamentStanding]]

        func tournaments(format: TournamentFormat, page: Int) async throws -> TournamentPage {
            TournamentPage(events: events, hasMore: false)
        }

        func standings(tournamentID: Tournament.ID) async throws -> [TournamentStanding] {
            standingsByEvent[tournamentID] ?? []
        }
    }

    @MainActor
    @Test
    func testLoadPublishesDeckRecordAndTopMetaArchetype() async {
        let deckID = UUID()
        let opponent = DeckArchetype(name: "Gardevoir ex")
        let matches = [
            MatchRecord(deckID: deckID, opponentArchetype: opponent, outcome: .win),
            MatchRecord(deckID: deckID, opponentArchetype: opponent, outcome: .win),
            MatchRecord(deckID: deckID, opponentArchetype: opponent, outcome: .loss),
            MatchRecord(deckID: UUID(), opponentArchetype: opponent, outcome: .loss)
        ]
        let event = Tournament(
            id: "event-1", name: "Regional Example",
            date: Date(timeIntervalSince1970: 1_700_000_000), players: 4
        )
        let standings = [
            standing(id: "1", archetype: "Dragapult ex"),
            standing(id: "2", archetype: "Dragapult ex"),
            standing(id: "3", archetype: "Gardevoir ex"),
            standing(id: "4", archetype: nil)
        ]
        let model = HomeCompetitionOverviewViewModel()
        await model.load(HomeCompetitionOverviewViewModel.LoadRequest(
            deckID: deckID,
            matchRepository: MatchStub(stored: matches),
            tournamentRepository: TournamentStub(events: [event], standingsByEvent: [event.id: standings]),
            logger: nil
        ))

        #expect((model.deckStatistics) == MatchStatistics(wins: 2, losses: 1))
        #expect((model.metaTopArchetype?.name) == "Dragapult ex")
        #expect(isApproximatelyEqual(model.metaTopShare ?? 0, 0.5, accuracy: 0.001))
        #expect((model.metaEventName) == "Regional Example")
    }

    @MainActor
    @Test
    func testLoadWithoutRepositoriesLeavesSummariesEmpty() async {
        let model = HomeCompetitionOverviewViewModel()
        await model.load(HomeCompetitionOverviewViewModel.LoadRequest(
            deckID: nil, matchRepository: nil, tournamentRepository: nil, logger: nil
        ))
        #expect((model.deckStatistics) == nil)
        #expect((model.metaTopArchetype) == nil)
    }

    private func standing(id: String, archetype: String?) -> TournamentStanding {
        TournamentStanding(
            id: id, playerName: "Player \(id)", placing: Int(id),
            archetypeID: archetype?.lowercased(), archetypeName: archetype, record: nil
        )
    }
}
