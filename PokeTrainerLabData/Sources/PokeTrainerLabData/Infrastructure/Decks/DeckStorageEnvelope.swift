import Foundation
import PokeTrainerLabDomain

struct DeckStorageEnvelope: Codable, Equatable {
    let version: Int
    let updatedAt: Date
    let decks: [Deck]
    let notes: [DeckNote]?

    init(
        version: Int = 1,
        updatedAt: Date = Date(),
        decks: [Deck],
        notes: [DeckNote]? = nil
    ) {
        self.version = version
        self.updatedAt = updatedAt
        self.decks = decks
        self.notes = notes
    }
}
