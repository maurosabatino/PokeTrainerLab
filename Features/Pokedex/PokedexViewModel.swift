import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class PokedexViewModel {
    var searchText = "" {
        didSet { scheduleFilter() }
    }

    /// Generation filter (nil = all). Derived from dex ranges, so it
    /// needs no PokéAPI fetch; applied immediately, no debounce.
    var selectedGeneration: Int? {
        didSet { applyFilter(query: searchText) }
    }

    /// Generations present in the loaded catalog, for the filter chips.
    /// Stored at load: the view reads this several times per render and
    /// recomputing map+Set+sort over ~1k species each time is waste
    /// (performance audit 2026-12-19).
    private(set) var availableGenerations: [Int] = []

    private(set) var catalog: PokedexCatalog?
    /// Filtered species, computed once per debounced query instead of on
    /// every view render (the view reads this several times per pass).
    private(set) var visibleSpecies: [PokedexSpecies] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let userProfileRepository: (any UserProfileRepository)?
    private let preferredLanguage: CardLanguage?
    private let buildUseCase = BuildPokedexUseCase()
    private let filterUseCase = FilterPokedexSpeciesUseCase()
    private let logger: AppLogger?
    @ObservationIgnored private var filterTask: Task<Void, Never>?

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

    /// Debounced like Search (180 ms there, 120 ms here: the species list
    /// is ~1k rows, not the full catalog). Cancelling the previous task is
    /// what makes fast typing collapse into one filter pass.
    private func scheduleFilter() {
        filterTask?.cancel()
        let query = searchText
        filterTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            guard let self, !Task.isCancelled, searchText == query else { return }
            applyFilter(query: query)
        }
    }

    private func applyFilter(query: String) {
        guard let catalog else {
            visibleSpecies = []
            return
        }
        let state = PerformanceSignpost.begin("PokedexFilter")
        visibleSpecies = filterUseCase.execute(
            FilterPokedexSpeciesUseCase.Input(
                species: catalog.species,
                query: query,
                generation: selectedGeneration
            )
        )
        PerformanceSignpost.end("PokedexFilter", state)
    }

    func species(dexID: Int) -> PokedexSpecies? {
        catalog?.species(dexID: dexID)
    }

    func load() async {
        guard catalog == nil, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            let language = preferredLanguage ?? userProfileRepository?.load().cardLanguage
            let built = try await Self.buildCatalog(
                repository: cardRepository, ownershipRepository: cardOwnershipRepository,
                language: language, useCase: buildUseCase, logger: logger
            )
            try Task.checkCancellation()
            catalog = built
            availableGenerations = PokedexGeneration.availableGenerations(
                dexIDs: catalog?.species.map(\.dexID) ?? []
            )
            applyFilter(query: searchText)
        } catch is CancellationError {
            // Leaving the screen cancels its load.
        } catch {
            logger?.error("Failed loading Pokédex catalog: \(error)")
            errorMessage = L10n.Pokedex.loadError
        }
        isLoading = false
    }

    private nonisolated static func buildCatalog(
        repository: CardRepository, ownershipRepository: CardOwnershipRepository?, language: CardLanguage?,
        useCase: BuildPokedexUseCase, logger: AppLogger?
    ) async throws -> PokedexCatalog {
        let interval = PerformanceSignpost.begin("PokedexBuild")
        defer { PerformanceSignpost.end("PokedexBuild", interval) }
        async let ownership = loadOwnedCopies(repository: ownershipRepository, logger: logger)
        var cards: [PokemonCard] = []
        if let language {
            cards = try await repository.cards(language: language)
            if language != .japanese {
                cards += try await repository.cards(language: .japanese)
            }
        }
        if cards.isEmpty {
            try Task.checkCancellation()
            cards = try await repository.cards()
        }
        let copies = await ownership
        try Task.checkCancellation()
        return try useCase.executeCancellable(.init(cards: cards, ownedCopiesByVariantID: copies))
    }

    private nonisolated static func loadOwnedCopies(
        repository: CardOwnershipRepository?, logger: AppLogger?
    ) async -> [String: Int] {
        guard let repository else { return [:] }
        do {
            let ownerships = try await repository.ownerships()
            return Dictionary(
                ownerships.map { ($0.variantID, max(0, $0.copiesCount)) },
                uniquingKeysWith: { $0.saturatedAdding($1) }
            )
        } catch is CancellationError {
            return [:]
        } catch {
            logger?.warning("Failed loading ownership for Pokédex: \(error)")
            return [:]
        }
    }
}
