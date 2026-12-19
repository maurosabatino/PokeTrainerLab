import Foundation

public protocol DeckRepository: Sendable {
    func decks() async throws -> [Deck]
    func deck(id: Deck.ID) async throws -> Deck?
    func save(_ deck: Deck) async throws
    /// Batch save for restore/iCloud apply: the archive is loaded and
    /// rewritten once for the whole batch (O(n)), instead of once per
    /// deck (O(n²) over the archive size). Later entries win on
    /// duplicate IDs, as sequential `save` calls would leave them;
    /// unlike sequential saves, a failure applies nothing.
    func saveAll(_ decks: [Deck]) async throws
    func delete(id: Deck.ID) async throws
    /// Batch delete with the same one-rewrite contract as `saveAll`;
    /// notes of deleted decks are removed with them, unknown IDs are
    /// ignored, as with `delete(id:)`.
    func deleteAll(ids: [Deck.ID]) async throws
}

public extension DeckRepository {
    func saveAll(_ decks: [Deck]) async throws {
        for deck in decks {
            try await save(deck)
        }
    }

    func deleteAll(ids: [Deck.ID]) async throws {
        for id in ids {
            try await delete(id: id)
        }
    }
}

public protocol DeckNoteRepository: Sendable {
    func notes(for deckIDs: [Deck.ID]) async throws -> [DeckNote]
    func note(for deckID: Deck.ID) async throws -> DeckNote?
    func save(_ note: DeckNote) async throws
    /// Batch save, one archive rewrite for the whole batch. Every
    /// note's deck must exist; validation happens before any write,
    /// so a failure applies nothing (sequential `save` could leave a
    /// partial batch behind).
    func saveAll(_ notes: [DeckNote]) async throws
    func delete(for deckID: Deck.ID) async throws
    /// Batch delete, one archive rewrite; unknown deck IDs ignored.
    func deleteAll(for deckIDs: [Deck.ID]) async throws
}

public extension DeckNoteRepository {
    func notes(for deckIDs: [Deck.ID]) async throws -> [DeckNote] {
        var result: [DeckNote] = []
        for id in deckIDs {
            try Task.checkCancellation()
            if let note = try await note(for: id) { result.append(note) }
        }
        return result
    }

    func saveAll(_ notes: [DeckNote]) async throws {
        for note in notes {
            try await save(note)
        }
    }

    func deleteAll(for deckIDs: [Deck.ID]) async throws {
        for deckID in deckIDs {
            try await delete(for: deckID)
        }
    }
}
