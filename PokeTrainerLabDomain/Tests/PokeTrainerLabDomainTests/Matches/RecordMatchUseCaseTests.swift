import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class RecordMatchUseCaseTests {
    @Test
    func test_record_persistsMatch() async throws {
        let repo = InMemoryMatchRecordRepository()
        let match = MatchRecord(
            deckID: UUID(),
            opponentArchetype: DeckArchetype(name: "Charizard ex"),
            outcome: .win,
            event: "Local Cup",
            format: .standard
        )
        try await RecordMatchUseCase().execute(match, repository: repo)
        let stored = try await repo.matches()
        #expect((stored.count) == 1)
        #expect((stored.first?.outcome) == .win)
    }

    @Test
    func test_delete_throwsNotFoundForUnknownMatch() async {
        let repo = InMemoryMatchRecordRepository()
        do {
            try await DeleteMatchUseCase().execute(matchID: UUID(), repository: repo)
            Issue.record(Comment(rawValue: "expected notFound error"))
        } catch let MatchRecordRepositoryError.notFound(id) {
            #expect(id != nil)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error: \(error)"))
        }
    }

    @Test
    func test_delete_removesExistingMatch() async throws {
        let match = MatchRecord(deckID: nil, opponentArchetype: DeckArchetype(name: "X"), outcome: .loss)
        let repo = InMemoryMatchRecordRepository(initial: [match])
        try await DeleteMatchUseCase().execute(matchID: match.id, repository: repo)
        let remaining = try await repo.matches()
        #expect(remaining.isEmpty)
    }
}
