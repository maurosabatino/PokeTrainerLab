import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class PokedexViewModel {
    var searchText = ""

    private(set) var catalog: PokedexCatalog?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let userProfileRepository: (any UserProfileRepository)?
    private let preferredLanguage: CardLanguage?
    private let buildUseCase = BuildPokedexUseCase()
    private let filterUseCase = FilterPokedexSpeciesUseCase()
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        preferredLanguage: CardLanguage? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.userProfileRepository = userProfileRepository
        self.preferredLanguage = preferredLanguage
        self.logger = logger
    }

    var visibleSpecies: [PokedexSpecies] {
        guard let catalog else { return [] }
        return filterUseCase.execute(
            FilterPokedexSpeciesUseCase.Input(species: catalog.species, query: searchText)
        )
    }

    func species(dexID: Int) -> PokedexSpecies? {
        catalog?.species(dexID: dexID)
    }

    func load() async {
        guard catalog == nil, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            let cards = try await cardRepository.cards()
            let ownedCopies = await loadOwnedCopies()
            let input = BuildPokedexUseCase.Input(
                cards: cardsInPreferredLanguage(cards),
                ownedCopiesByVariantID: ownedCopies
            )
            let useCase = buildUseCase
            catalog = await Task.detached(priority: .utility) {
                useCase.execute(input)
            }.value
        } catch {
            logger?.error("Failed loading Pokédex catalog: \(error)")
            errorMessage = L10n.Pokedex.loadError
        }
        isLoading = false
    }

    /// The catalog can hold several languages; the Pokédex shows the card
    /// language chosen in the profile when present, everything otherwise.
    private func cardsInPreferredLanguage(_ cards: [PokemonCard]) -> [PokemonCard] {
        guard let language = preferredLanguage ?? userProfileRepository?.load().cardLanguage else { return cards }
        let preferred = cards.filter { $0.language == language }
        return preferred.isEmpty ? cards : preferred
    }

    private func loadOwnedCopies() async -> [String: Int] {
        guard let cardOwnershipRepository else { return [:] }
        do {
            let ownerships = try await cardOwnershipRepository.ownerships()
            return Dictionary(uniqueKeysWithValues: ownerships.map { ($0.variantID, $0.copiesCount) })
        } catch {
            // Ownership is decoration here; species still load, logged.
            logger?.warning("Failed loading ownership for Pokédex: \(error)")
            return [:]
        }
    }
}
