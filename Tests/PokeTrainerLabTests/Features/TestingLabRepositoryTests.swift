import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class TestingLabRepositoryTests {
    private func makeRepository() throws -> UserDefaultsTestingLabRepository {
        let suiteName = "testing-lab-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return UserDefaultsTestingLabRepository(defaults: defaults)
    }

    @Test
    func testGauntletTargetsRoundTripAndReplacePerArchetype() async throws {
        let repository = try makeRepository()
        let deckID = UUID()
        try await repository.save(GauntletTarget(
            deckID: deckID, archetypeName: "Charizard ex", targetGames: 5,
            metaSharePercent: 18.5, source: .meta
        ))
        try await repository.save(GauntletTarget(
            deckID: deckID, archetypeName: "charizard EX", targetGames: 8
        ))
        try await repository.save(GauntletTarget(
            deckID: UUID(), archetypeName: "Gardevoir ex", targetGames: 3
        ))
        let targets = try await repository.targets(deckID: deckID)
        #expect((targets.count) == 1)
        #expect((targets.first?.targetGames) == 8)

        let target = try #require(targets.first)
        try await repository.deleteTarget(id: target.id)
        let remaining = try await repository.targets(deckID: deckID)
        #expect(remaining.isEmpty)
    }

    @Test
    func testSavedReviewIsOptInRoundTripAndDeletable() async throws {
        let repository = try makeRepository()
        let matchID = UUID()
        let missing = try await repository.review(matchID: matchID)
        #expect(missing == nil)

        try await repository.save(SavedGameReview(
            matchID: matchID, modelID: "gemini-test", text: "FACTS:\nYou won."
        ))
        let saved = try await repository.review(matchID: matchID)
        #expect((saved?.text) == "FACTS:\nYou won.")
        #expect((saved?.modelID) == "gemini-test")

        try await repository.deleteReview(matchID: matchID)
        let deleted = try await repository.review(matchID: matchID)
        #expect(deleted == nil)
    }
}
