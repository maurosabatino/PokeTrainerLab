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
    /// Unified sections (decks / Pokédex / personal tournaments) beside
    /// the card and expansion results.
    private(set) var globalResults = GlobalSearchUseCase.Results.empty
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
    private var allDecks: [Deck] = []
    private var allSpecies: [PokedexSpecies] = []
    private var allEvents: [PersonalEvent] = []
    private var searchIndex: [PokemonCard.ID: CardSearchIndex] = [:]

    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository?
    private let userProfileRepository: (any UserProfileRepository)?
    private let filterCardSetsUseCase = FilterCardSetsUseCase()
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    private let banListRepository: (any BanListRepository)?
    private let deckRepository: DeckRepository?
    private let personalEventRepository: PersonalEventRepository?
    private let globalSearchUseCase = GlobalSearchUseCase()
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase(),
        banListRepository: (any BanListRepository)? = nil,
        deckRepository: DeckRepository? = nil,
        personalEventRepository: PersonalEventRepository? = nil,
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.userProfileRepository = userProfileRepository
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
        self.banListRepository = banListRepository
        self.deckRepository = deckRepository
        self.personalEventRepository = personalEventRepository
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
            let built = await Task.detached(priority: .utility) {
                (
                    index: useCase.execute(cards: cards),
                    species: BuildPokedexUseCase().execute(
                        BuildPokedexUseCase.Input(cards: cards)
                    ).species
                )
            }.value
            PerformanceSignpost.end("SearchIndexBuild", indexState)
            allCards = cards
            searchIndex = built.index
            allSpecies = built.species
            await loadSets()
            await loadGlobalSections()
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

    /// Decks/events are decoration for global search: failures are logged
    /// and the card search keeps working, never blocked by them.
    private func loadGlobalSections() async {
        if let deckRepository {
            do {
                allDecks = try await deckRepository.decks()
            } catch {
                logger?.warning("Failed loading decks for global search: \(error)")
                allDecks = []
            }
        }
        if let personalEventRepository {
            do {
                allEvents = try await personalEventRepository.events()
            } catch {
                logger?.warning("Failed loading events for global search: \(error)")
                allEvents = []
            }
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
            globalResults = .empty
            return
        }
        expansionResults = filterCardSetsUseCase.execute(sets: allSets, query: searchText)
        globalResults = globalSearchUseCase.execute(GlobalSearchUseCase.Input(
            query: searchText, decks: allDecks, species: allSpecies, events: allEvents
        ))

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
