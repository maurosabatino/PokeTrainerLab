import Foundation

actor InMemoryDeckRepository: DeckRepository {
    private var decksStore: [Deck.ID: Deck] = [:]

    func decks() async throws -> [Deck] {
        decksStore.values.sorted { $0.name < $1.name }
    }

    func save(_ deck: Deck) async throws {
        decksStore[deck.id] = deck
    }

    func delete(id: Deck.ID) async throws {
        decksStore.removeValue(forKey: id)
    }
}
