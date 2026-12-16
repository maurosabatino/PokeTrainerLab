import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class DeckNoteViewModel {
    var title = ""
    var body = ""
    private(set) var hasLoaded = false
    private(set) var isSaving = false
    private(set) var errorMessage: String?

    private var note: DeckNote?
    private let deckID: Deck.ID
    private let repository: DeckNoteRepository
    private let logger: AppLogger?

    var hasChanges: Bool {
        hasLoaded && (title != (note?.title ?? "") || body != (note?.body ?? ""))
    }

    init(deckID: Deck.ID, repository: DeckNoteRepository, logger: AppLogger?) {
        self.deckID = deckID
        self.repository = repository
        self.logger = logger
    }

    func load() async {
        guard !hasLoaded else { return }
        errorMessage = nil
        do {
            let note = try await repository.note(for: deckID)
            try Task.checkCancellation()
            self.note = note
            title = note?.title ?? ""
            body = note?.body ?? ""
            hasLoaded = true
        } catch is CancellationError {
            return
        } catch {
            logger?.error("DeckNoteViewModel.load failed: \(error)")
            errorMessage = L10n.Decks.Notes.loadError
        }
    }

    func save() async -> Bool {
        guard hasChanges, !isSaving else { return false }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil

        var edited = note ?? DeckNote(deckID: deckID, body: body)
        edited.title = title
        edited.body = body
        edited.updatedAt = Date()
        do {
            try await UpdateDeckNoteUseCase().execute(edited, repository: repository)
            note = edited.isEmpty ? nil : edited
            return true
        } catch {
            logger?.error("DeckNoteViewModel.save failed: \(error)")
            errorMessage = L10n.Decks.Notes.saveError
            return false
        }
    }
}
