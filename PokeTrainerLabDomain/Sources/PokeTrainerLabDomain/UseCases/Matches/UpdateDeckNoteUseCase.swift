import Foundation

/// Save-or-update for the per-deck playbook note. Empty notes (title + body
/// both blank) are deleted instead of persisted — keeps the repository clean.
public struct UpdateDeckNoteUseCase: Sendable {
    public init() {}

    public func execute(_ note: DeckNote, repository: DeckNoteRepository) async throws {
        if note.isEmpty {
            try await repository.delete(for: note.deckID)
            return
        }
        try await repository.save(note)
    }
}
