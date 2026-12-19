import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class TestingLabRepositoryTests: XCTestCase {
    private func makeRepository() throws -> UserDefaultsTestingLabRepository {
        let suiteName = "testing-lab-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return UserDefaultsTestingLabRepository(defaults: defaults)
    }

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
        XCTAssertEqual(targets.count, 1)
        XCTAssertEqual(targets.first?.targetGames, 8)

        let target = try XCTUnwrap(targets.first)
        try await repository.deleteTarget(id: target.id)
        let remaining = try await repository.targets(deckID: deckID)
        XCTAssertTrue(remaining.isEmpty)
    }

    func testSavedReviewIsOptInRoundTripAndDeletable() async throws {
        let repository = try makeRepository()
        let matchID = UUID()
        let missing = try await repository.review(matchID: matchID)
        XCTAssertNil(missing)

        try await repository.save(SavedGameReview(
            matchID: matchID, modelID: "gemini-test", text: "FACTS:\nYou won."
        ))
        let saved = try await repository.review(matchID: matchID)
        XCTAssertEqual(saved?.text, "FACTS:\nYou won.")
        XCTAssertEqual(saved?.modelID, "gemini-test")

        try await repository.deleteReview(matchID: matchID)
        let deleted = try await repository.review(matchID: matchID)
        XCTAssertNil(deleted)
    }
}
