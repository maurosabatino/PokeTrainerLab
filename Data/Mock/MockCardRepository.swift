import Foundation

final class MockCardRepository: CardRepository {
    private let resourceNames: [String]

    init(
        resourceNames: [String] = [
            "me3.it-IT",
            "sv8.it-IT"
        ]
    ) {
        self.resourceNames = resourceNames
    }

    func cards() async throws -> [PokemonCard] {
        try MalieExpansionLoader.loadCards(resourceNames: resourceNames)
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        let resourceName = resourceName(from: set)

        return try MalieExpansionLoader.loadCards(
            resourceName: resourceName
        )
    }

    func card(id: PokemonCard.ID) async throws -> PokemonCard {
        guard let card = try await cards().first(where: { $0.id == id }) else {
            throw MockCardRepositoryError.cardNotFound(id)
        }

        return card
    }

    func cards(matchingDeckLimitID deckLimitID: String, language: CardLanguage) async throws -> [PokemonCard] {
        try await cards().filter {
            $0.identity.deckLimitID == deckLimitID && $0.language.identifier == language.identifier
        }
    }

    func cards(matchingName name: String, language: CardLanguage) async throws -> [PokemonCard] {
        let normalized = name.normalizedForSearch
        return try await cards().filter {
            $0.name.normalizedForSearch.contains(normalized) && $0.language.identifier == language.identifier
        }
    }

    // Deck import is not supported in the bundled/preview environment.
    func cards(setAbbreviation: String, collectorNumber: String, language: CardLanguage) async throws -> [PokemonCard] {
        []
    }

    private func resourceName(from set: CardSet) -> String {
        URL(fileURLWithPath: set.resourcePath)
            .deletingPathExtension()
            .lastPathComponent
    }
}
