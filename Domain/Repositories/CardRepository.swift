import Foundation

protocol CardRepository {
    func cards() async throws -> [PokemonCard]
    func cards(set: CardSet) async throws -> [PokemonCard]
    func card(id: PokemonCard.ID) async throws -> PokemonCard
    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard]
    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard]
}
