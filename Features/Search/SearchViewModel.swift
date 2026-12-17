import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class SearchViewModel {
    var searchText = ""

    var selectedCardType: CardType?

    var selectedTags: Set<CompetitiveTag> = []

    /// Regulation-mark format restriction. Defaults to `.all` (no
    /// restriction) so Search behaves exactly as before until the user
    /// picks Standard-only or Expanded in the filter sheet; the profile's
    /// competitive format is deliberately not preselected.
    var selectedFormatFilter: CardFormatFilter = .all

    private(set) var results: [PokemonCard] = []
    private(set) var expansionResults: [CardSet] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var hasActiveFilters: Bool {
        selectedCardType != nil || !selectedTags.isEmpty || selectedFormatFilter != .all
    }

    var activeFiltersCount: Int {
        (selectedCardType != nil ? 1 : 0) + selectedTags.count + (selectedFormatFilter != .all ? 1 : 0)
    }

    var isSearchActive: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasActiveFilters
    }

    private var allCards: [PokemonCard] = []
    private var allSets: [CardSet] = []
    private var searchIndex: [PokemonCard.ID: CardSearchIndex] = [:]

    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository?
    private let userProfileRepository: (any UserProfileRepository)?
    private let filterCardSetsUseCase = FilterCardSetsUseCase()
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    private let banListRepository: (any BanListRepository)?
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase(),
        banListRepository: (any BanListRepository)? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.userProfileRepository = userProfileRepository
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
        self.banListRepository = banListRepository
        self.logger = logger
    }

    func load() async {
        // Concurrent .task invocations must not double-fetch or race the
        // index assignment; a failed load stays retryable (isLoading reset).
        guard allCards.isEmpty, !isLoading else {
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            let cards = try await cardRepository.cards()
            let useCase = buildCardSearchIndexUseCase
            // Must escape @MainActor to build the index on a background thread.
            // A plain Task {} would inherit MainActor isolation and block the UI.
            let indexState = PerformanceSignpost.begin("SearchIndexBuild")
            let index = await Task.detached(priority: .utility) {
                useCase.execute(cards: cards)
            }.value
            PerformanceSignpost.end("SearchIndexBuild", indexState)
            allCards = cards
            searchIndex = index
            await loadSets()
            await updateResults(debounce: false)
        } catch {
            logger?.error("Failed loading search catalog: \(error)")
            errorMessage = L10n.Search.loadError
        }

        isLoading = false
    }

    private func loadSets() async {
        guard let cardSetRepository else { return }
        let language = userProfileRepository?.load().cardLanguage ?? .appDefault
        do {
            allSets = try await cardSetRepository.sets(language: language)
        } catch {
            // Cards still work; expansions just stay absent, logged honestly.
            logger?.warning("Failed loading expansions for search: \(error)")
            allSets = []
        }
    }

    func selectCardType(_ type: CardType?) {
        selectedCardType = type
    }

    func toggleTag(_ tag: CompetitiveTag) {
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    func selectFormatFilter(_ formatFilter: CardFormatFilter) {
        selectedFormatFilter = formatFilter
    }

    func resetFilters() {
        selectedCardType = nil
        selectedTags = []
        selectedFormatFilter = .all
    }

    struct Criteria: Hashable {
        let text: String
        let type: CardType?
        let tags: Set<CompetitiveTag>
        let formatFilter: CardFormatFilter
    }

    var criteria: Criteria {
        Criteria(
            text: searchText,
            type: selectedCardType,
            tags: selectedTags,
            formatFilter: selectedFormatFilter
        )
    }

    func updateResults(debounce: Bool = true) async {
        guard isSearchActive else {
            results = []
            expansionResults = []
            return
        }
        expansionResults = filterCardSetsUseCase.execute(sets: allSets, query: searchText)

        let request = criteria
        if debounce {
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        }
        let cards = allCards
        let indexByID = searchIndex
        // Reloaded per query so a Settings import applies immediately.
        let filterUseCase = FilterCardsUseCase(banLists: banListRepository?.banLists ?? .empty)
        let filter = CardFilter(
            query: request.text,
            cardTypes: request.type.map { Set([$0]) } ?? [],
            tags: request.tags,
            formatFilter: request.formatFilter
        )
        let filterState = PerformanceSignpost.begin("SearchFilter")
        let filtered = await Task.detached(priority: .userInitiated) {
            filterUseCase.execute(cards: cards, index: indexByID, filter: filter)
        }.value
        PerformanceSignpost.end("SearchFilter", filterState)
        guard !Task.isCancelled, criteria == request else { return }
        results = filtered
    }
}
