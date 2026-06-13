import Foundation

actor MalieRemoteCardRepository: CardRepository {
    private let expansionLoader: MalieRemoteExpansionLoader
    private let maxLoadedSets: Int

    private var loadedCardsByID: [PokemonCard.ID: PokemonCard] = [:]
    private var cardIDsBySetID: [CardSet.ID: [PokemonCard.ID]] = [:]
    private var loadedSetOrder: [CardSet.ID] = []

    init(expansionLoader: MalieRemoteExpansionLoader, maxLoadedSets: Int = 20) {
        self.expansionLoader = expansionLoader
        self.maxLoadedSets = maxLoadedSets
    }

    func cards() async throws -> [PokemonCard] {
        Array(loadedCardsByID.values)
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        if let cachedIDs = cardIDsBySetID[set.id] {
            return cachedIDs.compactMap { loadedCardsByID[$0] }
        }

        let cards = try await expansionLoader.loadCards(set: set)

        if loadedSetOrder.count >= maxLoadedSets, let oldest = loadedSetOrder.first {
            loadedSetOrder.removeFirst()
            cardIDsBySetID.removeValue(forKey: oldest)?.forEach {
                loadedCardsByID.removeValue(forKey: $0)
            }
        }

        let ids = cards.map(\.id)
        for card in cards {
            loadedCardsByID[card.id] = card
        }
        cardIDsBySetID[set.id] = ids
        loadedSetOrder.append(set.id)

        return cards
    }

    func card(id: PokemonCard.ID) async throws -> PokemonCard {
        guard let card = loadedCardsByID[id] else {
            throw MockCardRepositoryError.cardNotFound(id)
        }

        return card
    }

    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        loadedCardsByID.values.filter {
            $0.identity.deckLimitID == deckLimitID && $0.language.identifier == language.identifier
        }
    }

    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard] {
        let normalized = name.normalizedForSearch
        return loadedCardsByID.values.filter {
            $0.name.normalizedForSearch.contains(normalized) && $0.language.identifier == language.identifier
        }
    }
}
