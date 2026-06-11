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

    private func resourceName(from set: CardSet) -> String {
        URL(fileURLWithPath: set.resourcePath)
            .deletingPathExtension()
            .lastPathComponent
    }
}
