import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class DecksViewModel {
    private(set) var decks: [Deck] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let deckRepository: DeckRepository
    private let logger: AppLogger?

    init(
        deckRepository: DeckRepository,
        logger: AppLogger? = nil
    ) {
        self.deckRepository = deckRepository
        self.logger = logger
    }

    func load() async {
        isLoading = true
        errorMessage = nil

        do {
            decks = try await deckRepository.decks()
        } catch {
            logger?.error("Failed loading decks: \(error)")
            errorMessage = "Non riesco a caricare i mazzi. Riprova tra poco."
        }

        isLoading = false
    }

    func delete(deck: Deck) async {
        do {
            try await deckRepository.delete(id: deck.id)
            decks.removeAll { $0.id == deck.id }
        } catch {
            logger?.error("Failed deleting deck \(deck.id): \(error)")
            errorMessage = "Non riesco a eliminare il mazzo."
        }
    }

    /// Creates and persists an empty deck to build manually from the
    /// detail screen (slice 3.3). Returns `nil` for a blank name or when
    /// saving fails; the failure is surfaced through `errorMessage`.
    func createDeck(name: String) async -> Deck? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return nil }
        let deck = Deck(name: trimmedName)
        do {
            try await deckRepository.save(deck)
            deckAdded(deck)
            return deck
        } catch {
            logger?.error("Failed creating deck: \(error)")
            errorMessage = L10n.Decks.Create.failed
            return nil
        }
    }

    func deckAdded(_ deck: Deck) {
        if let index = decks.firstIndex(where: { $0.id == deck.id }) {
            decks[index] = deck
        } else {
            decks.append(deck)
            decks.sort { $0.name < $1.name }
        }
    }
}
