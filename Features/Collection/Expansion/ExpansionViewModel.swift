import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class ExpansionViewModel {
    private(set) var allCards: [PokemonCard] = []
    private(set) var filteredCards: [PokemonCard] = []
    private(set) var filteredSlots: [CardCollectionSlot] = []
    private(set) var slotOwnershipSummariesByID: [String: CardCollectionSlotOwnershipSummary] = [:]
    private(set) var ownershipSummary: ExpansionOwnershipSummary?
    private(set) var relevanceByDeckLimitID: [String: CompetitiveRelevance] = [:]
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var syncWarningMessage: String?
    private(set) var lastSyncSummary: CardSyncSummary?
    // Written by the selection actions in ExpansionViewModel+Selection.swift,
    // so these two cannot be private(set) like the rest of the state.
    var isSelectionModeEnabled = false
    var selectedSlotIDs: Set<String> = []
    private(set) var isApplyingBulkOwnership = false
    private(set) var bulkLocations: [StorageLocation] = []
    /// Open-set artwork prefetch progress; nil when idle or finished.
    private(set) var imagePrefetchProgress: ImagePrefetchProgress?
    private(set) var isCardImageOptedIn: Bool

    var displayMode: CollectionDisplayMode = .regular {
        didSet {
            persistPreferences()
            applyFilters()
        }
    }

    var sortMode: ExpansionSortMode = .collectorNumber {
        didSet {
            persistPreferences()
            applyFilters()
        }
    }

    var searchText = "" {
        didSet {
            applyFilters()
        }
    }

    var selectedCardType: CardType? {
        didSet {
            applyFilters()
        }
    }

    var selectedTags: Set<CompetitiveTag> = [] {
        didSet {
            applyFilters()
        }
    }

    /// Only cards played by the user's decks (any printing, by deckLimitID).
    var competitiveOnly = false {
        didSet {
            applyFilters()
        }
    }

    let set: CardSet

    var activeFiltersCount: Int {
        var count = selectedTags.count

        if selectedCardType != nil {
            count += 1
        }
        if competitiveOnly {
            count += 1
        }

        return count
    }

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let syncOrchestrator: (any CardSyncService)?
    private let filterCardsUseCase: FilterCardsUseCase
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    private let buildCollectionSlotsUseCase: BuildCollectionSlotsUseCase
    private let ownershipSummaryBuilder: ExpansionOwnershipSummaryBuilder
    private let preferencesStore: ExpansionViewPreferencesStore?
    private let logger: AppLogger?
    private let addCardsToCollectionUseCase: AddCardsToCollectionUseCase
    private let imagePrefetch: (any BackgroundImagePrefetching)?
    private let offlineDownloads: OfflineDownloadManager?
    private var deepRepository: (any DeepCollectionRepository)?
    private let deepUseCase = DeepCollectionUseCase()

    var canManageOfflineImages: Bool { offlineDownloads != nil }

    /// Planning estimate for the opt-in toggle, from the larger of the
    /// persisted cards and the set's declared total.
    var estimatedOfflineImageBytes: Int64 {
        ImageDownloadPolicy.estimatedCardImageBytes(cardCount: max(allCards.count, set.totalCount))
    }

    private(set) var isDownloadingCards = false

    private var ownershipsByVariantID: [String: CardOwnership] = [:]
    private var cardSearchIndex: [PokemonCard.ID: CardSearchIndex] = [:]

    init(
        set: CardSet,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        deckRepository: DeckRepository? = nil,
        syncOrchestrator: (any CardSyncService)? = nil,
        filterCardsUseCase: FilterCardsUseCase = FilterCardsUseCase(),
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase(),
        buildCollectionSlotsUseCase: BuildCollectionSlotsUseCase = BuildCollectionSlotsUseCase(),
        buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase = BuildExpansionMetadataUseCase(),
        buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase = BuildExpansionOwnershipSummaryUseCase(),
        buildSlotOwnershipSummaryUseCase: CardSlotOwnershipSummaryUseCase = CardSlotOwnershipSummaryUseCase(),
        preferencesStore: ExpansionViewPreferencesStore? = nil,
        logger: AppLogger? = nil,
        addCardsToCollectionUseCase: AddCardsToCollectionUseCase = AddCardsToCollectionUseCase(),
        imagePrefetch: (any BackgroundImagePrefetching)? = nil,
        offlineDownloads: OfflineDownloadManager? = nil,
        deepRepository: (any DeepCollectionRepository)? = nil
    ) {
        self.set = set
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.deckRepository = deckRepository
        self.syncOrchestrator = syncOrchestrator
        self.filterCardsUseCase = filterCardsUseCase
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
        self.buildCollectionSlotsUseCase = buildCollectionSlotsUseCase
        ownershipSummaryBuilder = ExpansionOwnershipSummaryBuilder(
            buildExpansionMetadataUseCase: buildExpansionMetadataUseCase,
            buildExpansionOwnershipSummaryUseCase: buildExpansionOwnershipSummaryUseCase,
            buildSlotOwnershipSummaryUseCase: buildSlotOwnershipSummaryUseCase
        )
        self.preferencesStore = preferencesStore
        self.logger = logger
        self.addCardsToCollectionUseCase = addCardsToCollectionUseCase
        self.imagePrefetch = imagePrefetch
        self.offlineDownloads = offlineDownloads
        self.deepRepository = deepRepository
        isCardImageOptedIn = offlineDownloads?.checkpoints.isCardImageOptedIn(set) ?? false

        let preferences = preferencesStore?.load() ?? .default
        displayMode = preferences.displayMode
        sortMode = preferences.sortMode
    }

    func configure(deepRepository: (any DeepCollectionRepository)?) {
        if self.deepRepository == nil {
            self.deepRepository = deepRepository
        }
    }

    func load() async {
        guard allCards.isEmpty else {
            await refreshOwnership()
            await loadCompetitiveRelevance()
            applyFilters()
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            var cards = try await cardRepository.cards(set: set)

            // On-demand sync: if this set has no cards persisted yet, fetch them
            // from upstream before showing the empty state. Mirrors the original
            // CardSyncCoordinator behaviour but isolated per-set.
            if cards.isEmpty, let orchestrator = syncOrchestrator {
                isDownloadingCards = true
                logger?.info("Set \(set.code)/\(set.language.identifier) is empty; downloading cards on demand")
                let result = await orchestrator.syncCards(setCode: set.code, language: set.language)
                applySyncResult(result)
                cards = try await cardRepository.cards(set: set)
                isDownloadingCards = false
                if cards.isEmpty, result.isPartial {
                    errorMessage = syncWarningMessage ?? L10n.Collection.Expansion.loadError
                }
            }

            let loadedCards = cards
            async let index = buildCardSearchIndexUseCase.buildCancellable(cards: loadedCards)
            let variantIDs = Set(loadedCards.map(\.identity.variantID))
            let ownerships = try await cardOwnershipRepository?.ownerships(for: variantIDs) ?? []
            let loadedIndex = try await index
            try Task.checkCancellation()
            allCards = loadedCards
            ownershipsByVariantID = ownerships.dictionaryByVariantID()
            cardSearchIndex = loadedIndex

            rebuildExpansionOwnershipSummary()
            await loadCompetitiveRelevance()
            applyFilters()
        } catch is CancellationError {
            isDownloadingCards = false
        } catch {
            logger?.error("Failed loading expansion \(set.code): \(error)")

            allCards = []
            filteredCards = []
            filteredSlots = []
            slotOwnershipSummariesByID = [:]
            ownershipSummary = nil
            errorMessage = L10n.Collection.Expansion.loadError
            isDownloadingCards = false
        }
    }

    /// Prefetches artwork for this open set only (max 4 concurrent, cached
    /// images skipped). The view's `.task` owns cancellation: leaving the
    /// set or opening another one stops adding downloads; visible cards
    /// keep loading on demand through `CachedAsyncImage` either way.
    func prefetchOpenSetImages() async {
        guard let imagePrefetch, !allCards.isEmpty else { return }
        let request = ImagePrefetchRequest(sets: [set], kind: .cardImages, maxConcurrent: 4)
        let result = await imagePrefetch.execute(request: request, language: set.language) { [weak self] value in
            Task { @MainActor in
                // Coalesce updates for the progress indicator.
                guard let self else { return }
                let current = self.imagePrefetchProgress.map { Int($0.fraction * 100) }
                if current != Int(value.fraction * 100) {
                    self.imagePrefetchProgress = value
                }
            }
        }
        imagePrefetchProgress = nil
        if result.failed > 0, !Task.isCancelled {
            logger?.warning("Open-set image prefetch for \(set.code): \(result.failed) failures")
        }
    }

    func setCardImageOptIn(_ enabled: Bool) {
        isCardImageOptedIn = enabled
        Task { await offlineDownloads?.setCardImageOptIn(enabled, for: set) }
    }

    var canRetrySync: Bool {
        syncOrchestrator != nil && !isDownloadingCards && lastSyncSummary?.isPartial == true
    }

    /// Targeted retry for a partial set: re-syncs only this set/language,
    /// even when some cards are already persisted.
    func retrySync() async {
        guard let syncOrchestrator, !isDownloadingCards else { return }
        isDownloadingCards = true
        errorMessage = nil
        let result = await syncOrchestrator.syncCards(setCode: set.code, language: set.language)
        applySyncResult(result)
        do {
            allCards = try await cardRepository.cards(set: set)
            let ownerships = try await cardOwnershipRepository?.ownerships() ?? []
            ownershipsByVariantID = ownerships.dictionaryByVariantID()
            cardSearchIndex = buildCardSearchIndexUseCase.execute(cards: allCards)
            rebuildExpansionOwnershipSummary()
            applyFilters()
            if allCards.isEmpty, result.isPartial {
                errorMessage = syncWarningMessage ?? L10n.Collection.Expansion.loadError
            }
        } catch {
            logger?.error("Failed reloading expansion \(set.code) after retry: \(error)")
            errorMessage = L10n.Collection.Expansion.loadError
        }
        isDownloadingCards = false
    }

    private func applySyncResult(_ result: CardSyncSummary) {
        lastSyncSummary = result
        guard result.isPartial else {
            syncWarningMessage = nil
            return
        }
        let partial = result.partialCoverage.first { $0.scope == .cards } ?? result.partialCoverage.first
        syncWarningMessage = L10n.Collection.Expansion.partialSync(
            obtained: partial?.obtainedCount ?? 0,
            expected: partial?.expectedCount ?? 0
        )
        logger?.warning(
            "Partial sync for \(set.code): failures=\(result.failures.count) "
                + "detailFailures=\(result.detailFailures.count) complete=\(result.isComplete)"
        )
    }

    /// Foto-style bulk actions over the selection: ±1 copy for every
    /// selected printing (clamped at zero), placements trimmed when
    /// copies disappear.
    func applyBulkOwnershipDelta(_ delta: Int) async {
        guard let cardOwnershipRepository, !selectedSlotIDs.isEmpty else { return }
        isApplyingBulkOwnership = true
        defer { isApplyingBulkOwnership = false }
        do {
            let variantIDs = Set(selectedVariantIDs)
            let changed = deepUseCase.bulkOwnershipDelta(
                ownerships: Array(ownershipsByVariantID.values),
                variantIDs: variantIDs, delta: delta
            )
            try await cardOwnershipRepository.saveAll(
                changed.filter { $0.copiesCount > 0 }
            )
            try await cardOwnershipRepository.deleteOwnerships(
                for: changed.filter { $0.copiesCount == 0 }.map(\.variantID)
            )
            if delta < 0, let deepRepository {
                let placements = Dictionary(grouping: try await deepRepository.placements(), by: \.variantID)
                let trimmed = Dictionary(changed.map { row in
                    (row.variantID, deepUseCase.trimmedToOwned(
                        placements: placements[row.variantID] ?? [],
                        variantID: row.variantID, ownedCopies: row.copiesCount
                    ))
                }, uniquingKeysWith: { _, latest in latest })
                try await deepRepository.savePlacements(trimmed)
            }
            let ids = Set(allCards.map(\.identity.variantID))
            ownershipsByVariantID = try await cardOwnershipRepository.ownerships(for: ids).dictionaryByVariantID()
            rebuildExpansionOwnershipSummary()
            applyFilters()
            exitSelectionMode()
        } catch {
            logger?.error("Failed bulk ownership delta for set \(set.code): \(error)")
            errorMessage = L10n.Collection.Expansion.updateError
        }
    }

    func addSelectedSlotsToCollection() async {
        await applyBulkOwnershipDelta(1)
    }

    /// Assigns every unassigned copy of the selected printings to a
    /// physical place (bulk shelving after a sweep/purchase).
    func assignSelectedToLocation(_ locationID: UUID) async {
        guard let deepRepository, !selectedSlotIDs.isEmpty else { return }
        isApplyingBulkOwnership = true
        defer { isApplyingBulkOwnership = false }
        do {
            let placements = Dictionary(grouping: try await deepRepository.placements(), by: \.variantID)
            var replacements: [String: [CopyPlacement]] = [:]
            for variantID in selectedVariantIDs {
                let owned = ownershipsByVariantID[variantID]?.copiesCount ?? 0
                let own = placements[variantID] ?? []
                let unassigned = deepUseCase.unassignedCopies(
                    placements: own, variantID: variantID, ownedCopies: owned
                )
                guard unassigned > 0 else { continue }
                let updated = try deepUseCase.assigning(
                    placements: own, variantID: variantID, ownedCopies: owned,
                    locationID: locationID, quantity: unassigned
                )
                replacements[variantID] = updated
            }
            try await deepRepository.savePlacements(replacements)
            exitSelectionMode()
        } catch {
            logger?.error("Failed bulk assign for set \(set.code): \(error)")
            errorMessage = L10n.Collection.Expansion.updateError
        }
    }

    func loadBulkLocations() async {
        guard let deepRepository else { return }
        do {
            bulkLocations = try await deepRepository.locations()
                .filter { !$0.isArchived }
        } catch {
            logger?.warning("Bulk locations load failed: \(error)")
            bulkLocations = []
        }
    }

    var selectedVariantIDs: [String] {
        filteredSlots
            .filter { selectedSlotIDs.contains($0.id) }
            .map { $0.representativeCard.identity.variantID }
    }

    func refreshOwnership() async {
        guard let cardOwnershipRepository,
              !allCards.isEmpty
        else {
            return
        }

        do {
            let ids = Set(allCards.map(\.identity.variantID))
            let ownerships = try await cardOwnershipRepository.ownerships(for: ids)
            try Task.checkCancellation()
            ownershipsByVariantID = ownerships.dictionaryByVariantID()

            rebuildExpansionOwnershipSummary()
            rebuildSlotOwnershipSummaries()
        } catch is CancellationError {
            return
        } catch {
            logger?.error("Failed refreshing ownership for set \(set.code): \(error)")
            errorMessage = L10n.Collection.Expansion.updateError
        }
    }

    private func rebuildSlotOwnershipSummaries() {
        slotOwnershipSummariesByID = ownershipSummaryBuilder.slotSummaries(
            slots: filteredSlots,
            ownershipsByVariantID: ownershipsByVariantID
        )
    }

    private func loadCompetitiveRelevance() async {
        guard let deckRepository else {
            relevanceByDeckLimitID = [:]
            return
        }
        do {
            let decks = try await deckRepository.decks()
            relevanceByDeckLimitID = ComputeCompetitiveRelevanceUseCase().execute(decks: decks)
        } catch {
            logger?.warning("Failed loading decks for competitive relevance: \(error)")
            relevanceByDeckLimitID = [:]
        }
    }

    func relevance(for card: PokemonCard) -> CompetitiveRelevance? {
        relevanceByDeckLimitID[card.identity.deckLimitID]
    }

    // Internal (not private) because resetFilters() in
    // ExpansionViewModel+Selection.swift calls it from another file.
    func applyFilters() {
        filteredCards = filterCardsUseCase.execute(
            cards: allCards,
            index: cardSearchIndex,
            filter: CardFilter(
                query: searchText,
                cardTypes: selectedCardType.map { [$0] } ?? [],
                tags: selectedTags
            )
        )
        if competitiveOnly {
            filteredCards = filteredCards.filter { relevance(for: $0) != nil }
        }

        filteredSlots = ExpansionSlotSorter.sort(
            buildCollectionSlotsUseCase.execute(cards: filteredCards),
            mode: sortMode
        )

        rebuildSlotOwnershipSummaries()
    }

    private func rebuildExpansionOwnershipSummary() {
        ownershipSummary = ownershipSummaryBuilder.expansionSummary(
            set: set,
            cards: allCards,
            ownerships: Array(ownershipsByVariantID.values)
        )
    }

    private func persistPreferences() {
        preferencesStore?.save(
            ExpansionViewPreferences(
                displayMode: displayMode,
                sortMode: sortMode
            )
        )
    }
}
