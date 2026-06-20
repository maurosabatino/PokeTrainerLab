import Foundation
import Observation
import PokeTrainerLabDomain
import PokeTrainerLabData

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
    private let syncOrchestrator: SyncOrchestrator?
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
        syncOrchestrator: SyncOrchestrator? = nil,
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
                if result.hasFailures {
                    logger?.warning("On-demand sync failed for \(set.code): \(result.failures.first?.message ?? "?")")
                }
                cards = try await cardRepository.cards(set: set)
                isDownloadingCards = false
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
