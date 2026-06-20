import Foundation

public protocol DeckRepository: Sendable {
    func decks() async throws -> [Deck]
    func deck(id: Deck.ID) async throws -> Deck?
    func save(_ deck: Deck) async throws
    func delete(id: Deck.ID) async throws
}

public protocol DeckNoteRepository: Sendable {
    func note(for deckID: Deck.ID) async throws -> DeckNote?
    func save(_ note: DeckNote) async throws
    func delete(for deckID: Deck.ID) async throws
}
