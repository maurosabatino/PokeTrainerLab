import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class TournamentDeckImportTests: XCTestCase {
    @MainActor
    func testImportPreservesEveryLineWhenLocalCatalogIsEmpty() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let database = try AppDatabase.inMemory()
        let repository = FileDeckRepository(fileURL: directory.appendingPathComponent("decks.json"))
        let line = DeckImportLine(quantity: 4, name: "Dreepy", setCode: "TWM", collectorNumber: "128", section: .pokemon)
        let model = DeckImportViewModel(
            cardRepository: database.cardRepository, deckRepository: repository,
            userProfileRepository: TournamentTestProfile(), tournamentDecklist: [line], initialDeckName: "Dragapult"
        )

        await model.importDeck()
        guard case .resolved(let preview, _, _) = model.state else {
            return XCTFail("Expected a preview containing the unresolved tournament line")
        }
        XCTAssertEqual(preview.unresolvedImportLines, [line])
        let saved = await model.saveDeck()
        XCTAssertEqual(saved?.id, preview.id)
        let reloaded = try await repository.deck(id: preview.id)
        XCTAssertEqual(reloaded?.unresolvedImportLines, [line])
    }
}

private struct TournamentTestProfile: UserProfileRepository {
    func load() -> UserProfile { .default }
    func save(_ profile: UserProfile) {}
}
