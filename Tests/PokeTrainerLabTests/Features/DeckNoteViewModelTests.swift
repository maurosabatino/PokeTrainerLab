import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class DeckNoteViewModelTests: XCTestCase {
    @MainActor
    func testFailedSavePreservesDraftAndRetryPersistsIt() async throws {
        let deckID = UUID()
        let repository = FailingOnceDeckNoteRepository()
        let model = DeckNoteViewModel(deckID: deckID, repository: repository, logger: nil)
        await model.load()
        model.title = "Against Dragapult"
        model.body = "Set up a second attacker."

        let firstResult = await model.save()
        XCTAssertFalse(firstResult)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(model.hasChanges)
        XCTAssertEqual(model.body, "Set up a second attacker.")

        let retryResult = await model.save()
        XCTAssertTrue(retryResult)
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.hasChanges)
        let saved = try await repository.note(for: deckID)
        XCTAssertEqual(saved?.title, model.title)
        XCTAssertEqual(saved?.body, model.body)

        model.title = ""
        model.body = ""
        let deleteResult = await model.save()
        XCTAssertTrue(deleteResult)
        let deleted = try await repository.note(for: deckID)
        XCTAssertNil(deleted)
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
