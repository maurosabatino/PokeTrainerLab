import XCTest
@testable import PokeTrainerLabDomain

final class RecordMatchUseCaseTests: XCTestCase {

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
        XCTAssertEqual(stored.count, 1)
        XCTAssertEqual(stored.first?.outcome, .win)
    }

    func test_delete_throwsNotFoundForUnknownMatch() async {
        let repo = InMemoryMatchRecordRepository()
        do {
            try await DeleteMatchUseCase().execute(matchID: UUID(), repository: repo)
            XCTFail("expected notFound error")
        } catch let MatchRecordRepositoryError.notFound(id) {
            XCTAssertNotNil(id)
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func test_delete_removesExistingMatch() async throws {
        let match = MatchRecord(deckID: nil, opponentArchetype: DeckArchetype(name: "X"), outcome: .loss)
        let repo = InMemoryMatchRecordRepository(initial: [match])
        try await DeleteMatchUseCase().execute(matchID: match.id, repository: repo)
        let remaining = try await repo.matches()
        XCTAssertTrue(remaining.isEmpty)
    }
}
