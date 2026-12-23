import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class DeckNoteViewModelTests {
    @MainActor
    @Test
    func testFailedSavePreservesDraftAndRetryPersistsIt() async throws {
        let deckID = UUID()
        let repository = FailingOnceDeckNoteRepository()
        let model = DeckNoteViewModel(deckID: deckID, repository: repository, logger: nil)
        await model.load()
        model.title = "Against Dragapult"
        model.body = "Set up a second attacker."

        let firstResult = await model.save()
        #expect(!firstResult)
        #expect((model.errorMessage) != nil)
        #expect(model.hasChanges)
        #expect((model.body) == "Set up a second attacker.")

        let retryResult = await model.save()
        #expect(retryResult)
        #expect((model.errorMessage) == nil)
        #expect(!(model.hasChanges))
        let saved = try await repository.note(for: deckID)
        #expect((saved?.title) == (model.title))
        #expect((saved?.body) == (model.body))

        model.title = ""
        model.body = ""
        let deleteResult = await model.save()
        #expect(deleteResult)
        let deleted = try await repository.note(for: deckID)
        #expect(deleted == nil)
    }
}

private actor FailingOnceDeckNoteRepository: DeckNoteRepository {
    private enum SaveError: Error { case unavailable }

    private var shouldFail = true
    private var storedNote: DeckNote?

    func note(for deckID: Deck.ID) async throws -> DeckNote? {
        storedNote
    }

    func save(_ note: DeckNote) async throws {
        if shouldFail {
            shouldFail = false
            throw SaveError.unavailable
        }
        storedNote = note
    }

    func delete(for deckID: Deck.ID) async throws {
        storedNote = nil
    }
}
