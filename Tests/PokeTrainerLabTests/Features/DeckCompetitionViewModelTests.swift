import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class DeckCompetitionViewModelTests: XCTestCase {
    @MainActor
    func testMatchEditsRefreshStatisticsAndReloadFromArchive() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let deck = Deck(name: "Tracked deck")
        let repository = FileMatchRepository(fileURL: directory.appendingPathComponent("competition.json"))
        let model = DeckCompetitionViewModel(deckID: deck.id, matchRepository: repository, matchupRepository: repository, logger: nil)
        let opponent = DeckArchetype(name: "Gardevoir ex")
        let record = MatchRecord(deckID: deck.id, opponentArchetype: opponent, outcome: .loss, event: "League Cup")

        await model.load()
        let created = await model.save(record)
        XCTAssertTrue(created)
        XCTAssertEqual(model.statistics, MatchStatistics(losses: 1))

        let edited = MatchRecord(
            id: record.id, deckID: deck.id, opponentArchetype: opponent, outcome: .tie, event: "League Cup"
        )
        let saved = await model.save(edited)
        XCTAssertTrue(saved)
        XCTAssertEqual(model.statistics.winRate, 0.5)
        XCTAssertEqual(model.byArchetype.first?.stats.ties, 1)
        XCTAssertEqual(model.byEvent.first?.name, "League Cup")

        await model.load()
        XCTAssertEqual(model.matches, [edited])
        await model.delete(edited)
        XCTAssertEqual(model.statistics, .empty)
    }
}
