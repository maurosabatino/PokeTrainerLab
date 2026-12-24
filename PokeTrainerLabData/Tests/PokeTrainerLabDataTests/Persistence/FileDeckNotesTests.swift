import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class FileDeckNotesTests {
    @Test
    func testNotesPersistAlongsideLegacyDecksAndAreDeletedWithTheirDeck() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = directory.appendingPathComponent("decks.json")
        let first = Deck(name: "First")
        let second = Deck(name: "Second")
        let legacy = """
        {
          "version": 1,
          "updatedAt": "2026-01-01T00:00:00Z",
          "decks": [{
            "id": "\(first.id.uuidString)", "name": "\(first.name)", "cards": [], "unresolvedImportLines": []
          }]
        }
        """
        try Data(legacy.utf8).write(to: file)
        let repository = FileDeckRepository(fileURL: file)
        let legacyDeck = try await repository.deck(id: first.id)
        let legacyNote = try await repository.note(for: first.id)
        #expect(legacyDeck == first)
        #expect(legacyNote == nil)

        try await repository.save(second)
        let note = DeckNote(deckID: first.id, body: "Turn one\nSet up the Bench.", updatedAt: .distantPast)
        let otherNote = DeckNote(deckID: second.id, title: "Matchups", body: "")
        try await repository.save(note)
        try await repository.save(otherNote)

        var renamed = first
        renamed.name = "Renamed"
        try await repository.save(renamed)

        let reopened = FileDeckRepository(fileURL: file)
        let reloadedNote = try await reopened.note(for: first.id)
        #expect(reloadedNote == note)
        try await reopened.delete(id: first.id)
        let deletedNote = try await reopened.note(for: first.id)
        let retainedNote = try await reopened.note(for: second.id)
        #expect(deletedNote == nil)
        #expect((retainedNote?.title) == (otherNote.title))

        do {
            try await reopened.save(note)
            Issue.record(Comment(rawValue: "Saving a note for a deleted deck should fail"))
        } catch FileDeckRepositoryError.deckNotFound(let id) {
            #expect(id == (first.id))
        }
    }
}
