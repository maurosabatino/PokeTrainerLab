import Foundation

@MainActor
final class ExpansionViewModel: ObservableObject {
    @Published private(set) var allCards: [PokemonCard] = []
    @Published private(set) var filteredCards: [PokemonCard] = []
    @Published private(set) var filteredSlots: [CardCollectionSlot] = []
    @Published private(set) var slotOwnershipSummariesByID: [String: CardCollectionSlotOwnershipSummary] = [:]
    @Published private(set) var ownershipSummary: ExpansionOwnershipSummary?
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var isSelectionModeEnabled = false
    @Published private(set) var selectedSlotIDs: Set<String> = []
    @Published private(set) var isApplyingBulkOwnership = false

    @Published var displayMode: CollectionDisplayMode = .regular {
        didSet {
            persistPreferences()
            applyFilters()
        }
    }

    @Published var sortMode: ExpansionSortMode = .collectorNumber {
        didSet {
            persistPreferences()
            applyFilters()
        }
    }

    @Published var searchText = "" {
        didSet {
            applyFilters()
        }
    }

    @Published var selectedCardType: CardType? {
        didSet {
            applyFilters()
        }
    }

    @Published var selectedTags: Set<CompetitiveTag> = [] {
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
    private let filterCardsUseCase: FilterCardsUseCase
    private let buildCollectionSlotsUseCase: BuildCollectionSlotsUseCase
    private let buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase
    private let buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase
    private let buildSlotOwnershipSummaryUseCase: BuildCardCollectionSlotOwnershipSummaryUseCase
    private let preferencesStore: ExpansionViewPreferencesStore?
    private let logger: AppLogger?
    private let addCardsToCollectionUseCase: AddCardsToCollectionUseCase

    private var ownershipsByVariantID: [String: CardOwnership] = [:]

    init(
        set: CardSet,
        cardRepository: CardRepository,
        cardOwnershipRepository: CardOwnershipRepository? = nil,
        filterCardsUseCase: FilterCardsUseCase = FilterCardsUseCase(),
        buildCollectionSlotsUseCase: BuildCollectionSlotsUseCase = BuildCollectionSlotsUseCase(),
        buildExpansionMetadataUseCase: BuildExpansionMetadataUseCase = BuildExpansionMetadataUseCase(),
        buildExpansionOwnershipSummaryUseCase: BuildExpansionOwnershipSummaryUseCase = BuildExpansionOwnershipSummaryUseCase(),
        buildSlotOwnershipSummaryUseCase: BuildCardCollectionSlotOwnershipSummaryUseCase = BuildCardCollectionSlotOwnershipSummaryUseCase(),
        preferencesStore: ExpansionViewPreferencesStore? = nil,
        logger: AppLogger? = nil,
        addCardsToCollectionUseCase: AddCardsToCollectionUseCase = AddCardsToCollectionUseCase()
    ) {
        self.set = set
        self.cardRepository = cardRepository
        self.cardOwnershipRepository = cardOwnershipRepository
        self.filterCardsUseCase = filterCardsUseCase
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

            let cards = try await cardsTask
            let ownerships = try await ownershipsTask

            allCards = cards
            ownershipsByVariantID = Dictionary(
                uniqueKeysWithValues: ownerships.map { ownership in
                    (
                        ownership.variantID,
                        ownership
                    )
                }
            )

            rebuildExpansionOwnershipSummary()
            applyFilters()
        } catch {
            logger?.error("Failed loading expansion \(set.code): \(error)")

            allCards = []
            filteredCards = []
            filteredSlots = []
            slotOwnershipSummariesByID = [:]
            ownershipSummary = nil
            errorMessage = "Non riesco a caricare questa espansione. Riprova tra poco."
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

            ownershipsByVariantID = Dictionary(
                uniqueKeysWithValues: ownerships.map { ownership in
                    (
                        ownership.variantID,
                        ownership
                    )
                }
            )

            rebuildExpansionOwnershipSummary()
            applyFilters()
            exitSelectionMode()
        } catch {
            logger?.error("Failed adding selected slots to collection for set \(set.code): \(error)")
            errorMessage = "Non riesco ad aggiornare la collezione. Riprova tra poco."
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

            ownershipsByVariantID = Dictionary(
                uniqueKeysWithValues: ownerships.map { ownership in
                    (
                        ownership.variantID,
                        ownership
                    )
                }
            )

            rebuildExpansionOwnershipSummary()
            rebuildSlotOwnershipSummaries()
        } catch {
            logger?.error("Failed refreshing ownership for set \(set.code): \(error)")
            errorMessage = "Non riesco ad aggiornare la collezione. Riprova tra poco."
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

                return cardTypePriority(lhs.representativeCard.cardType) < cardTypePriority(rhs.representativeCard.cardType)
            }
        }
    }

    private func collectorSortValue(_ slot: CardCollectionSlot) -> Int {
        slot.representativeCard.collectorNumber.numeric ?? Int.max
    }

    private func cardTypePriority(_ cardType: CardType) -> Int {
        switch cardType {
        case .pokemon:
            0

        case .trainer:
            1

        case .energy:
            2

        case .unknown:
            3
        }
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
