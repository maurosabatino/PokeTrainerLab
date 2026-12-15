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
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var syncWarningMessage: String?
    private(set) var lastSyncSummary: CardSyncSummary?
    private(set) var isSelectionModeEnabled = false
    private(set) var selectedSlotIDs: Set<String> = []
    private(set) var isApplyingBulkOwnership = false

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

    let set: CardSet

    var activeFiltersCount: Int {
        var count = selectedTags.count

        if selectedCardType != nil {
            count += 1
        }

        return count
    }

    private let cardRepository: CardRepository
    private let cardOwnershipRepository: CardOwnershipRepository?
    private let syncOrchestrator: (any CardSyncService)?
    private let filterCardsUseCase: FilterCardsUseCase
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    private let buildCollectionSlotsUseCase: BuildCollectionSlotsUseCase
    private let buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase
    private let buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase
    private let buildSlotOwnershipSummaryUseCase: CardSlotOwnershipSummaryUseCase
    private let preferencesStore: ExpansionViewPreferencesStore?
    private let logger: AppLogger?
    private let addCardsToCollectionUseCase: AddCardsToCollectionUseCase

    private(set) var isDownloadingCards = false

    private var ownershipsByVariantID: [String: CardOwnership] = [:]
    private var cardSearchIndex: [PokemonCard.ID: CardSearchIndex] = [:]

    init(
        set: CardSet,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        syncOrchestrator: (any CardSyncService)? = nil,
        filterCardsUseCase: FilterCardsUseCase = FilterCardsUseCase(),
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase(),
        buildCollectionSlotsUseCase: BuildCollectionSlotsUseCase = BuildCollectionSlotsUseCase(),
        buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase = BuildExpansionMetadataUseCase(),
        buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase = BuildExpansionOwnershipSummaryUseCase(),
        buildSlotOwnershipSummaryUseCase: CardSlotOwnershipSummaryUseCase = CardSlotOwnershipSummaryUseCase(),
        preferencesStore: ExpansionViewPreferencesStore? = nil,
        logger: AppLogger? = nil,
        addCardsToCollectionUseCase: AddCardsToCollectionUseCase = AddCardsToCollectionUseCase()
    ) {
        self.set = set
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.syncOrchestrator = syncOrchestrator
        self.filterCardsUseCase = filterCardsUseCase
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
        self.buildCollectionSlotsUseCase = buildCollectionSlotsUseCase
        self.buildExpansionMetadataUseCase = buildExpansionMetadataUseCase
        self.buildExpansionOwnershipSummaryUseCase = buildExpansionOwnershipSummaryUseCase
        self.buildSlotOwnershipSummaryUseCase = buildSlotOwnershipSummaryUseCase
        self.preferencesStore = preferencesStore
        self.logger = logger
        self.addCardsToCollectionUseCase = addCardsToCollectionUseCase

        let preferences = preferencesStore?.load() ?? .default
        displayMode = preferences.displayMode
        sortMode = preferences.sortMode
    }

    func load() async {
        guard allCards.isEmpty else {
            await refreshOwnership()
            return
        }
        isLoading = true
        errorMessage = nil

        do {
            async let cardsTask = cardRepository.cards(set: set)
            async let ownershipsTask = cardOwnershipRepository?.ownerships() ?? []

            var cards = try await cardsTask
            let ownerships = try await ownershipsTask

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

            allCards = cards
            ownershipsByVariantID = ownerships.dictionaryByVariantID()
            cardSearchIndex = buildCardSearchIndexUseCase.execute(cards: cards)

            rebuildExpansionOwnershipSummary()
            applyFilters()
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

        isLoading = false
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

    func selectDisplayMode(_ mode: CollectionDisplayMode) {
        displayMode = mode
    }

    func selectSortMode(_ mode: ExpansionSortMode) {
        sortMode = mode
    }

    func selectCardType(_ cardType: CardType?) {
        selectedCardType = cardType
    }

    func toggleTag(_ tag: CompetitiveTag) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    func resetFilters() {
        searchText = ""
        selectedCardType = nil
        selectedTags = []
        applyFilters()
    }

    func enterSelectionMode() {
        isSelectionModeEnabled = true
    }

    func exitSelectionMode() {
        isSelectionModeEnabled = false
        selectedSlotIDs = []
    }

    func toggleSelection(slotID: String) {
        guard isSelectionModeEnabled else {
            return
        }

        if selectedSlotIDs.contains(slotID) {
            selectedSlotIDs.remove(slotID)
        } else {
            selectedSlotIDs.insert(slotID)
        }
    }

    func addSelectedSlotsToCollection() async {
        guard let cardOwnershipRepository,
              !selectedSlotIDs.isEmpty
        else {
            return
        }

        isApplyingBulkOwnership = true

        do {
            let selectedVariantIDs = filteredSlots
                .filter { slot in
                    selectedSlotIDs.contains(slot.id)
                }
                .map { slot in
                    slot.representativeCard.identity.variantID
                }

            try await addCardsToCollectionUseCase.execute(
                variantIDs: selectedVariantIDs,
                repository: cardOwnershipRepository
            )

            let ownerships = try await cardOwnershipRepository.ownerships()

            ownershipsByVariantID = ownerships.dictionaryByVariantID()

            rebuildExpansionOwnershipSummary()
            applyFilters()
            exitSelectionMode()
        } catch {
            logger?.error("Failed adding selected slots to collection for set \(set.code): \(error)")
            errorMessage = L10n.Collection.Expansion.updateError
        }

        isApplyingBulkOwnership = false
    }

    func refreshOwnership() async {
        guard let cardOwnershipRepository,
              !allCards.isEmpty
        else {
            return
        }

        do {
            let ownerships = try await cardOwnershipRepository.ownerships()

            ownershipsByVariantID = ownerships.dictionaryByVariantID()

            rebuildExpansionOwnershipSummary()
            rebuildSlotOwnershipSummaries()
        } catch {
            logger?.error("Failed refreshing ownership for set \(set.code): \(error)")
            errorMessage = L10n.Collection.Expansion.updateError
        }
    }

    private func rebuildSlotOwnershipSummaries() {
        slotOwnershipSummariesByID = Dictionary(
            uniqueKeysWithValues: filteredSlots.map { slot in
                let summary = buildSlotOwnershipSummaryUseCase.execute(
                    slot: slot,
                    ownershipsByVariantID: ownershipsByVariantID
                )

                return (
                    slot.id,
                    summary
                )
            }
        )
    }

    private func applyFilters() {
        filteredCards = filterCardsUseCase.execute(
            cards: allCards,
            index: cardSearchIndex,
            filter: CardFilter(
                query: searchText,
                cardTypes: selectedCardType.map { [$0] } ?? [],
                tags: selectedTags
            )
        )

        filteredSlots = sortSlots(
            buildCollectionSlotsUseCase.execute(cards: filteredCards)
        )

        rebuildSlotOwnershipSummaries()
    }

    private func rebuildExpansionOwnershipSummary() {
        let metadata = buildExpansionMetadataUseCase.execute(
            set: set,
            cards: allCards
        )

        ownershipSummary = buildExpansionOwnershipSummaryUseCase.execute(
            set: set,
            cards: allCards,
            metadata: metadata,
            ownerships: Array(ownershipsByVariantID.values)
        )
    }

    private func sortSlots(_ slots: [CardCollectionSlot]) -> [CardCollectionSlot] {
        switch sortMode {
        case .collectorNumber:
            slots.sorted { lhs, rhs in
                collectorSortValue(lhs) < collectorSortValue(rhs)
            }

        case .name:
            slots.sorted { lhs, rhs in
                lhs.representativeCard.name.localizedCaseInsensitiveCompare(
                    rhs.representativeCard.name
                ) == .orderedAscending
            }

        case .cardType:
            slots.sorted { lhs, rhs in
                if lhs.representativeCard.cardType == rhs.representativeCard.cardType {
                    return collectorSortValue(lhs) < collectorSortValue(rhs)
                }

                return lhs.representativeCard.cardType.sortPriority < rhs.representativeCard.cardType.sortPriority
            }
        }
    }

    private func collectorSortValue(_ slot: CardCollectionSlot) -> Int {
        slot.representativeCard.collectorNumber.numeric ?? Int.max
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
