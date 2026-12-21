import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class ExpansionViewModel {
    private(set) var allCards: [PokemonCard] = []
    private(set) var filteredCards: [PokemonCard] = []
    private(set) var filteredSlots: [CardCollectionSlot] = []
    var binderSlots: [CardCollectionSlot] = []
    private(set) var binderOwnedIDs: Set<String> = []
    private(set) var binderVisibleIDs: Set<String> = []
    var isQuickEditing = false
    var quickEditError: String?
    private(set) var slotOwnershipSummariesByID: [String: CardCollectionSlotOwnershipSummary] = [:]
    private(set) var ownershipSummary: ExpansionOwnershipSummary?
    /// Dex-style set statistics for the dedicated stats screen,
    /// computed on demand in `makeStats()` when that screen opens.
    /// They used to recompute on every ownership rebuild and render
    /// as a header card inside this screen — wasted work on the
    /// grid's hot path, so nothing stats-shaped is stored here.
    private(set) var relevanceByDeckLimitID: [String: CompetitiveRelevance] = [:]
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var syncWarningMessage: String?
    private(set) var lastSyncSummary: CardSyncSummary?
    // Written by the selection actions in ExpansionViewModel+Selection.swift,
    // so these two cannot be private(set) like the rest of the state.
    var isSelectionModeEnabled = false
    var selectedSlotIDs: Set<String> = []
    /// Slot snapshots captured at selection time: a selection made
    /// before a filter/search hides the slot still applies (and is
    /// counted as hidden), instead of silently dropping out.
    var selectedSlotsByID: [String: CardCollectionSlot] = [:]
    /// Photos-style drag selection session, written by the selection
    /// extension: anchor slot, selection snapshot at drag start, and
    /// whether the drag selects or deselects (from the anchor state).
    /// Session internals are never read by views, so they stay out of
    /// observation: a drag fires updates at touch rate and must not
    /// invalidate anything beyond the selection itself.
    @ObservationIgnored var dragSelectionAnchorID: String?
    @ObservationIgnored var dragSelectionBaseIDs: Set<String> = []
    @ObservationIgnored var dragSelectionBaseSlotsByID: [String: CardCollectionSlot] = [:]
    @ObservationIgnored var dragSelectionSelects = true
    @ObservationIgnored var dragSelectionOrderedIDs: [String] = []
    @ObservationIgnored var dragSelectionIndexByID: [String: Int] = [:]
    @ObservationIgnored var dragSelectionSlotsByID: [String: CardCollectionSlot] = [:]
    @ObservationIgnored var dragSelectionCurrentID: String?
    private(set) var bulkStatusMessage: String?
    private(set) var isApplyingBulkOwnership = false
    private(set) var bulkLocations: [StorageLocation] = []
    /// Language bulk ±1 applies to; defaults to the set catalog.
    var bulkLanguage: CardLanguage?
    /// Show only slots owned in this copy language.
    var ownedLanguageFilter: CardLanguage? {
        didSet { if self.ownedLanguageFilter != oldValue { applyFilters() } }
    }
    /// Visible Tutte/Possedute/Mancanti segment. A slot counts as
    /// owned when any of its variants has copies, matching the
    /// regular completion in the statistics header.
    var ownershipFilter: ExpansionOwnershipFilter = .all {
        didSet { if ownershipFilter != oldValue { applyFilters() } }
    }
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
        didSet { if searchText != oldValue { applyFilters(debounce: true) } }
    }

    @ObservationIgnored private var filterTask: Task<Void, Never>?
    @ObservationIgnored private var ownershipRevision = UUID()

    @discardableResult
    func advanceOwnershipRevision() -> UUID {
        ownershipRevision = UUID()
        return ownershipRevision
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
    let cardOwnershipRepository: CardOwnershipRepository?
    private let deckRepository: DeckRepository?
    private let syncOrchestrator: (any CardSyncService)?
    private let filterCardsUseCase: FilterCardsUseCase
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    let buildCollectionSlotsUseCase: BuildCollectionSlotsUseCase
    private let ownershipSummaryBuilder: ExpansionOwnershipSummaryBuilder
    private let preferencesStore: ExpansionViewPreferencesStore?
    let logger: AppLogger?
    private let addCardsToCollectionUseCase: AddCardsToCollectionUseCase
    private let offlineDownloads: OfflineDownloadManager?
    var deepRepository: (any DeepCollectionRepository)?
    private var priceWatchRepository: (any PriceWatchRepository)?
    let deepUseCase = DeepCollectionUseCase()

    var canManageOfflineImages: Bool { offlineDownloads != nil }

    /// Planning estimate for the opt-in toggle, from the larger of the
    /// persisted cards and the set's declared total.
    var estimatedOfflineImageBytes: Int64 {
        ImageDownloadPolicy.estimatedCardImageBytes(cardCount: max(allCards.count, set.totalCount))
    }

    private(set) var isDownloadingCards = false

    var ownershipsByVariantID: [String: CardOwnership] = [:]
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
        self.offlineDownloads = offlineDownloads
        self.deepRepository = deepRepository
        isCardImageOptedIn = offlineDownloads?.checkpoints.isCardImageOptedIn(set) ?? false

        let preferences = preferencesStore?.load() ?? .default
        displayMode = preferences.displayMode
        sortMode = preferences.sortMode
    }

    func configure(
        deepRepository: (any DeepCollectionRepository)?,
        priceWatchRepository: (any PriceWatchRepository)? = nil
    ) {
        if self.deepRepository == nil {
            self.deepRepository = deepRepository
        }
        if self.priceWatchRepository == nil {
            self.priceWatchRepository = priceWatchRepository
        }
    }

    var hiddenSelectedCount: Int {
        let visible = Set(filteredSlots.map(\.id))
        return selectedSlotIDs.subtracting(visible).count
    }

    var selectedSlots: [CardCollectionSlot] {
        selectedSlotIDs.compactMap { selectedSlotsByID[$0] }
            .sorted { $0.id < $1.id }
    }

    func load() async {
        guard allCards.isEmpty else {
            await refreshOwnership()
            await loadCompetitiveRelevance()
            await applyFilters().value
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
            rebuildBinderSlots()
            ownershipsByVariantID = ownerships.dictionaryByVariantID()
            cardSearchIndex = loadedIndex

            rebuildExpansionOwnershipSummary()
            await loadCompetitiveRelevance()
            await applyFilters().value
        } catch is CancellationError {
            isDownloadingCards = false
        } catch {
            logger?.error("Failed loading expansion \(set.code): \(error)")

            filterTask?.cancel()
            allCards = []
            rebuildBinderSlots()
            filteredCards = []
            filteredSlots = []
            slotOwnershipSummariesByID = [:]
            ownershipSummary = nil
            errorMessage = L10n.Collection.Expansion.loadError
            isDownloadingCards = false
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
        guard let syncOrchestrator, !isDownloadingCards, !isQuickEditing, !isApplyingBulkOwnership else { return }
        advanceOwnershipRevision()
        isDownloadingCards = true
        errorMessage = nil
        let result = await syncOrchestrator.syncCards(setCode: set.code, language: set.language)
        applySyncResult(result)
        do {
            let cards = try await cardRepository.cards(set: set)
            async let index = buildCardSearchIndexUseCase.buildCancellable(cards: cards)
            let ids = Set(cards.map(\.id))
            let ownerships = try await cardOwnershipRepository?.ownerships(for: ids) ?? []
            let loadedIndex = try await index
            try Task.checkCancellation()
            allCards = cards
            rebuildBinderSlots()
            ownershipsByVariantID = ownerships.dictionaryByVariantID()
            cardSearchIndex = loadedIndex
            rebuildExpansionOwnershipSummary()
            await applyFilters().value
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
        // A top-level failure (e.g. set detail unreachable) carries no
        // coverage row: fall back to the set's declared total instead
        // of reporting a meaningless "0 of 0".
        syncWarningMessage = L10n.Collection.Expansion.partialSync(
            obtained: partial?.obtainedCount ?? 0,
            expected: max(partial?.expectedCount ?? 0, set.totalCount)
        )
        logger?.warning(
            "Partial sync for \(set.code): failures=\(result.failures.count) "
                + "detailFailures=\(result.detailFailures.count) complete=\(result.isComplete)"
        )
    }

    /// Foto-style bulk actions over the selection: ±1 copy for every
    /// selected slot (clamped at zero). Removal lands on the
    /// printing actually owned, additions on the representative;
    /// hidden (filtered-out) selections count too. Ownership and
    /// placement trims persist as batches, with feedback.
    func applyBulkOwnershipDelta(_ delta: Int) async {
        guard let cardOwnershipRepository, !selectedSlotIDs.isEmpty,
              !isQuickEditing, !isDownloadingCards, !isApplyingBulkOwnership else { return }
        advanceOwnershipRevision()
        isApplyingBulkOwnership = true
        defer { isApplyingBulkOwnership = false }
        do {
            let ownerships = Array(ownershipsByVariantID.values)
            let variantIDs = Set(selectedSlots.compactMap { slot in
                deepUseCase.bulkTargetVariantID(
                    slotVariantIDs: slot.variants.map(\.identity.variantID),
                    representativeVariantID: slot.representativeCard
                        .identity.variantID,
                    ownerships: ownerships, delta: delta
                )
            })
            let changed = deepUseCase.bulkOwnershipDelta(
                ownerships: ownerships, variantIDs: variantIDs, delta: delta,
                language: bulkLanguage ?? set.language,
                catalogLanguage: set.language
            )
            try await cardOwnershipRepository.saveAll(
                changed.filter { $0.copiesCount > 0 }
            )
            try await cardOwnershipRepository.deleteOwnerships(
                for: changed.filter { $0.copiesCount == 0 }.map(\.variantID)
            )
            if delta < 0, let deepRepository, !changed.isEmpty {
                let placements = Dictionary(grouping: try await deepRepository.placements(), by: \.variantID)
                var batch: [String: [CopyPlacement]] = [:]
                for row in changed {
                    batch[row.variantID] = deepUseCase.trimmedToOwned(
                        placements: placements[row.variantID] ?? [],
                        variantID: row.variantID, ownedCopies: row.copiesCount
                    )
                }
                try await deepRepository.savePlacementsBatch(batch)
            }
            let ids = Set(allCards.map(\.identity.variantID))
            ownershipsByVariantID = try await cardOwnershipRepository.ownerships(for: ids).dictionaryByVariantID()
            rebuildExpansionOwnershipSummary()
            applyFilters()
            bulkStatusMessage = L10n.Deep.Bulk.updatedFeedback(changed.count)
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
    /// physical place (bulk shelving after a sweep/purchase), in one
    /// batch write, reporting moved vs already-placed/unowned. The
    /// selection survives when nothing could move.
    func assignSelectedToLocation(_ locationID: UUID) async {
        guard let deepRepository, !selectedSlotIDs.isEmpty else { return }
        isApplyingBulkOwnership = true
        defer { isApplyingBulkOwnership = false }
        do {
            let placements = Dictionary(grouping: try await deepRepository.placements(), by: \.variantID)
            var batch: [String: [CopyPlacement]] = [:]
            var movedCopies = 0
            var skippedSlots = 0
            for slot in selectedSlots {
                var movedForSlot = 0
                for variant in slot.variants {
                    let variantID = variant.identity.variantID
                    let owned = ownershipsByVariantID[variantID]?.copiesCount ?? 0
                    let own = placements[variantID] ?? []
                    let unassigned = deepUseCase.unassignedCopies(
                        placements: own, variantID: variantID, ownedCopies: owned
                    )
                    guard unassigned > 0 else { continue }
                    batch[variantID] = try deepUseCase.assigning(
                        placements: own, variantID: variantID,
                        ownedCopies: owned, locationID: locationID,
                        quantity: unassigned
                    )
                    movedForSlot += unassigned
                }
                movedCopies += movedForSlot
                if movedForSlot == 0 { skippedSlots += 1 }
            }
            if !batch.isEmpty {
                try await deepRepository.savePlacementsBatch(batch)
            }
            bulkStatusMessage = L10n.Deep.Bulk.movedFeedback(
                moved: movedCopies, skipped: skippedSlots
            )
            if movedCopies > 0 { exitSelectionMode() }
        } catch {
            logger?.error("Failed bulk assign for set \(set.code): \(error)")
            errorMessage = L10n.Collection.Expansion.updateError
        }
    }

    /// Bulk watchlist with one threshold for the selection.
    /// Existing watches keep their creation date and notification
    /// guards; the whole selection saves as one batch.
    func addSelectedToWatchlist(thresholdEUR: Double) async {
        guard let priceWatchRepository, !selectedSlotIDs.isEmpty,
              thresholdEUR.isFinite, thresholdEUR > 0 else { return }
        isApplyingBulkOwnership = true
        defer { isApplyingBulkOwnership = false }
        do {
            let existing = Dictionary(
                try await priceWatchRepository.watchItems()
                    .map { ($0.variantID, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let items = selectedSlots.map { slot -> PriceWatchItem in
                let card = slot.representativeCard
                if let watch = existing[card.id] {
                    return watch.updatingThreshold(thresholdEUR)
                }
                return PriceWatchItem(card: card, thresholdEUR: thresholdEUR)
            }
            try await priceWatchRepository.saveAll(items)
            bulkStatusMessage = L10n.Deep.Bulk.watchlistSaved(items.count)
            exitSelectionMode()
        } catch {
            logger?.error("Failed bulk watchlist for set \(set.code): \(error)")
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

    func refreshOwnership() async {
        guard let cardOwnershipRepository,
              !allCards.isEmpty, !isQuickEditing, !isApplyingBulkOwnership, !isDownloadingCards
        else {
            return
        }

        let revision = advanceOwnershipRevision()
        do {
            let ids = Set(allCards.map(\.identity.variantID))
            let ownerships = try await cardOwnershipRepository.ownerships(for: ids)
            try Task.checkCancellation()
            guard revision == ownershipRevision else { return }
            let updated = ownerships.dictionaryByVariantID()
            guard updated != ownershipsByVariantID else { return }
            ownershipsByVariantID = updated
            rebuildExpansionOwnershipSummary()
            await applyFilters().value
        } catch is CancellationError {
            return
        } catch {
            guard revision == ownershipRevision else { return }
            logger?.error("Failed refreshing ownership for set \(set.code): \(error)")
            errorMessage = L10n.Collection.Expansion.updateError
        }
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

    /// Compute from immutable snapshots and publish only the latest result.
    /// The detail sheet can close while indexing, searching or editing copies.
    @discardableResult
    func applyFilters(debounce: Bool = false) -> Task<Void, Never> {
        filterTask?.cancel()
        let input = FilterInput(
            cards: allCards, index: cardSearchIndex, binderSlots: binderSlots,
            cardFilter: CardFilter(query: searchText, cardTypes: selectedCardType.map { [$0] } ?? [],
                                   tags: selectedTags),
            competitiveIDs: competitiveOnly ? Set(relevanceByDeckLimitID.keys) : nil,
            displayMode: displayMode, sort: sortMode, ownershipFilter: ownershipFilter,
            ownerships: ownershipsByVariantID, ownedLanguage: ownedLanguageFilter,
            catalogLanguage: set.language
        )
        let task = Task { [weak self, filterCardsUseCase, buildCollectionSlotsUseCase, ownershipSummaryBuilder] in
            if debounce {
                try? await Task.sleep(for: .milliseconds(250))
            }
            guard !Task.isCancelled else { return }
            let worker = Task.detached(priority: .userInitiated) {
                Self.computeFilter(input, filter: filterCardsUseCase, grouping: buildCollectionSlotsUseCase,
                                   summaries: ownershipSummaryBuilder)
            }
            let output = await withTaskCancellationHandler {
                await worker.value
            } onCancel: { worker.cancel() }
            guard let self, !Task.isCancelled, let output else { return }
            // Avoid invalidating the grid when the detail sheet was read-only.
            if filteredCards != output.cards { filteredCards = output.cards }
            if filteredSlots != output.slots { filteredSlots = output.slots }
            if slotOwnershipSummariesByID != output.summaries { slotOwnershipSummariesByID = output.summaries }
            if binderOwnedIDs != output.ownedIDs { binderOwnedIDs = output.ownedIDs }
            if binderVisibleIDs != output.visibleIDs { binderVisibleIDs = output.visibleIDs }
        }
        filterTask = task
        return task
    }

    private struct FilterInput: Sendable {
        let cards: [PokemonCard]
        let index: [PokemonCard.ID: CardSearchIndex]
        let binderSlots: [CardCollectionSlot]
        let cardFilter: CardFilter
        let competitiveIDs: Set<String>?
        let displayMode: CollectionDisplayMode
        let sort: ExpansionSortMode
        let ownershipFilter: ExpansionOwnershipFilter
        let ownerships: [String: CardOwnership]
        let ownedLanguage: CardLanguage?
        let catalogLanguage: CardLanguage
    }

    private struct FilterOutput: Sendable {
        let cards: [PokemonCard]
        let slots: [CardCollectionSlot]
        let summaries: [String: CardCollectionSlotOwnershipSummary]
        let visibleIDs: Set<String>
        let ownedIDs: Set<String>
    }

    private nonisolated static func computeFilter(
        _ input: FilterInput,
        filter: FilterCardsUseCase,
        grouping: BuildCollectionSlotsUseCase,
        summaries: ExpansionOwnershipSummaryBuilder
    ) -> FilterOutput? {
        let interval = PerformanceSignpost.begin("ExpansionFilter")
        defer { PerformanceSignpost.end("ExpansionFilter", interval) }
        let unfiltered = input.competitiveIDs == nil && input.cardFilter.query.normalizedForSearch.isEmpty
            && input.cardFilter.cardTypes.isEmpty && input.cardFilter.tags.isEmpty
        let cards: [PokemonCard]
        let grouped: [CardCollectionSlot]
        if unfiltered {
            cards = input.cards
            grouped = input.binderSlots
        } else {
            guard let results = filter.execute(
                cards: input.cards, index: input.index, filter: input.cardFilter, limit: input.cards.count
            ) else { return nil }
            cards = results.cards.filter { input.competitiveIDs?.contains($0.identity.deckLimitID) ?? true }
            grouped = grouping.execute(cards: cards)
        }
        guard !Task.isCancelled else { return nil }
        let slots = input.displayMode == .regular ? grouped : grouped.flatMap(Self.separateSlot)
        let sorted = unfiltered && input.displayMode == .regular && input.sort == .collectorNumber
            ? slots : ExpansionSlotSorter.sort(slots, mode: input.sort)
        let ownedIDs = Set(input.binderSlots.lazy.filter {
            $0.variants.contains { input.ownerships[$0.id]?.isOwned == true }
        }.map(\.id))
        let visible = sorted.filter { slot in
            if let language = input.ownedLanguage,
               !slot.variants.contains(where: {
                   (input.ownerships[$0.id]?.copies(in: language, catalogLanguage: input.catalogLanguage) ?? 0) > 0
               }) { return false }
            switch input.ownershipFilter {
            case .all: return true
            case .owned: return slot.variants.contains { input.ownerships[$0.id]?.isOwned == true }
            case .missing: return !slot.variants.contains { input.ownerships[$0.id]?.isOwned == true }
            }
        }
        guard !Task.isCancelled else { return nil }
        return FilterOutput(
            cards: cards, slots: visible,
            summaries: summaries.slotSummaries(slots: visible, ownershipsByVariantID: input.ownerships),
            visibleIDs: Set(visible.map { Self.regularSlotIdentity($0.representativeCard).rawValue }),
            ownedIDs: ownedIDs
        )
    }

    /// Single choke point for ownership-derived state: every load,
    /// retry, bulk edit and external refresh lands here. Only the
    /// cheap summary rebuilds; breakdown statistics wait until the
    /// dedicated stats screen asks for them.
    func rebuildExpansionOwnershipSummary() {
        ownershipSummary = ownershipSummaryBuilder.expansionSummary(
            set: set,
            cards: allCards,
            ownerships: Array(ownershipsByVariantID.values)
        )
    }

    /// Statistics snapshot for the dedicated stats screen, built
    /// from the already-loaded cards — no extra query. Called when
    /// the screen is pushed, never during grid scrolling/filtering.
    func makeStats() -> ExpansionStats? {
        ExpansionStatsBuilder.build(
            cards: allCards,
            ownershipsByVariantID: ownershipsByVariantID,
            summary: ownershipSummary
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
