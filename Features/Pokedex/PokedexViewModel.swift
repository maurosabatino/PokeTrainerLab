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
    /// True while the full catalog rebuilds — including the background
    /// refresh behind a snapshot, where the grid stays visible.
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    /// The visible catalog is the persisted snapshot (summary counts, no
    /// printings) and the background refresh has not replaced it yet.
    private(set) var isShowingSnapshot = false
    /// A fresh full catalog has landed at least once; `load()` is then
    /// a no-op for the rest of this view model's life.
    private(set) var hasLoadedFreshCatalog = false
    /// The last background refresh failed while a snapshot stayed on
    /// screen, so summary-only details can stop shimmering and say so.
    private(set) var refreshFailed = false

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    /// Language the visible catalog/snapshot was built for. Resolved
    /// at init (explicit override, else the stored profile) so the
    /// snapshot can be validated instantly; re-checked at `load()` in
    /// case the profile language changed in between.
    private var preferredLanguage: CardLanguage?
    private let explicitLanguage: CardLanguage?
    private let userProfileRepository: (any UserProfileRepository)?
    private let snapshotStore: PokedexSnapshotStore?
    private let buildUseCase = BuildPokedexUseCase()
    private let filterUseCase = FilterPokedexSpeciesUseCase()
    private let logger: AppLogger?
    @ObservationIgnored private var filterTask: Task<Void, Never>?

    init(
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        preferredLanguage: CardLanguage? = nil,
        snapshotStore: PokedexSnapshotStore? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        let language = preferredLanguage ?? userProfileRepository?.load().cardLanguage
        self.preferredLanguage = language
        explicitLanguage = preferredLanguage
        self.userProfileRepository = userProfileRepository
        self.snapshotStore = snapshotStore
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

    /// Full catalog rebuild. With a snapshot on screen this is the
    /// background refresh: the grid stays up, then the fresh catalog
    /// (with printings) replaces the snapshot and is re-saved for the
    /// next launch. A failed refresh keeps the snapshot visible and
    /// stays retryable instead of blanking the screen into an error.
    func load() async {
        guard !isLoading else { return }
        // Compare context before the early return: a fresh catalog for
        // the previous language is not fresh for this one.
        let currentLanguage = explicitLanguage ?? userProfileRepository?.load().cardLanguage
        if currentLanguage != preferredLanguage {
            preferredLanguage = currentLanguage
            catalog = nil
            isShowingSnapshot = false
            hasLoadedFreshCatalog = false
            visibleSpecies = []
            availableGenerations = []
        }
        guard !hasLoadedFreshCatalog else { return }
        isLoading = true
        defer { isLoading = false }
        errorMessage = nil
        refreshFailed = false
        do {
            if catalog == nil, let cached = await readSnapshot(language: currentLanguage) {
                try Task.checkCancellation()
                catalog = cached
                isShowingSnapshot = true
                availableGenerations = PokedexGeneration.availableGenerations(dexIDs: cached.species.map(\.dexID))
                applyFilter(query: searchText)
            }
            try Task.checkCancellation()
            let built = try await Self.buildCatalog(
                repository: cardRepository, ownershipRepository: cardOwnershipRepository,
                language: preferredLanguage, useCase: buildUseCase, logger: logger
            )
            try Task.checkCancellation()
            catalog = built
            isShowingSnapshot = false
            hasLoadedFreshCatalog = true
            refreshFailed = false
            availableGenerations = PokedexGeneration.availableGenerations(
                dexIDs: catalog?.species.map(\.dexID) ?? []
            )
            applyFilter(query: searchText)
            await persistSnapshot(of: built)
        } catch is CancellationError {
            // Leaving the screen cancels its load.
        } catch {
            logger?.error("Failed loading Pokédex catalog: \(error)")
            if catalog == nil {
                errorMessage = L10n.Pokedex.loadError
            } else {
                refreshFailed = true
            }
        }
    }

    private func readSnapshot(language: CardLanguage?) async -> PokedexCatalog? {
        guard let snapshotStore else { return nil }
        let worker = Task.detached(priority: .userInitiated) { () -> PokedexCatalog? in
            guard !Task.isCancelled,
                  let snapshot = snapshotStore.load(language: language),
                  !Task.isCancelled else { return nil }
            return snapshot.makeCatalog()
        }
        return await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    /// Build and write the snapshot off the main actor, including the
    /// name normalization and capping done before JSON encoding.
    private func persistSnapshot(of built: PokedexCatalog) async {
        guard let snapshotStore else { return }
        let (language, logger) = (preferredLanguage, logger)
        let worker = Task.detached(priority: .utility) {
            guard !Task.isCancelled else { return }
            let snapshot = PokedexSnapshot(catalog: built, language: language)
            guard !Task.isCancelled else { return }
            do {
                try snapshotStore.save(snapshot)
            } catch {
                logger?.warning("Failed saving Pokédex snapshot: \(error)")
            }
        }
        await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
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
        return try useCase.executeCancellable(.init(
            cards: cards, ownedCopiesByVariantID: copies,
            speciesLanguageCode: language?.identifier ?? Bundle.main.preferredLocalizations.first ?? "en"
        ))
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
