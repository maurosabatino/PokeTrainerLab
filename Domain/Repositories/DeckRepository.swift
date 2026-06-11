import Foundation

protocol DeckRepository {
    func decks() async throws -> [Deck]
    func save(_ deck: Deck) async throws
    func delete(id: Deck.ID) async throws
}
