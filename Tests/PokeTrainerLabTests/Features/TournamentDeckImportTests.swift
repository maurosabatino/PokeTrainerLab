import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class TournamentDeckImportTests {
    @MainActor
    @Test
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
        guard case .resolved(let preview, _, _, _) = model.state else {
            Issue.record(Comment(rawValue: "Expected a preview containing the unresolved tournament line"))
            return
        }
        #expect((preview.unresolvedImportLines) == [line])
        let saved = await model.saveDeck()
        #expect((saved?.id) == (preview.id))
        let reloaded = try await repository.deck(id: preview.id)
        #expect((reloaded?.unresolvedImportLines) == [line])
    }
}

private struct TournamentTestProfile: UserProfileRepository {
    func load() -> UserProfile { .default }
    func save(_ profile: UserProfile) {}
}
