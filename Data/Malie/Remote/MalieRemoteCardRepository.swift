import Foundation

actor MalieRemoteCardRepository: CardRepository {
    private let expansionLoader: MalieRemoteExpansionLoader
    private var loadedCardsByID: [PokemonCard.ID: PokemonCard] = [:]

    init(expansionLoader: MalieRemoteExpansionLoader) {
        self.expansionLoader = expansionLoader
    }

    func cards() async throws -> [PokemonCard] {
        Array(loadedCardsByID.values)
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        let cards = try await expansionLoader.loadCards(set: set)

        for card in cards {
            loadedCardsByID[card.id] = card
        }

        return cards
    }

    func card(id: PokemonCard.ID) async throws -> PokemonCard {
        guard let card = loadedCardsByID[id] else {
            throw MockCardRepositoryError.cardNotFound(id)
        }

        return card
    }
}
