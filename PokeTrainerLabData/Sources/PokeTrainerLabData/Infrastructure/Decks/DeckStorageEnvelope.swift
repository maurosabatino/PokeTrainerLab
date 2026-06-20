import Foundation
import PokeTrainerLabDomain

struct DeckStorageEnvelope: Codable, Equatable {
    let version: Int
    let updatedAt: Date
    let decks: [Deck]

    init(
        version: Int = 1,
        updatedAt: Date = Date(),
        decks: [Deck]
    ) {
        self.version = version
        self.updatedAt = updatedAt
        self.decks = decks
    }
}
