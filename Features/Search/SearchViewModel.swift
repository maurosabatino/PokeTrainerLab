import Foundation
import Observation
import PokeTrainerLabDomain

@Observable
@MainActor
final class SearchViewModel {
    /// Result caps (performance audit 2026-12-19, Search pre-debounce):
    /// a broad query over the whole catalog must not materialize or diff
    /// an unbounded array. Totals are published alongside, so the UI
    /// declares the truncation and asks for a narrower query.
    nonisolated static let cardResultsLimit = 200
    nonisolated static let expansionResultsLimit = 24
    nonisolated static let globalResultsLimitPerSection = 5

    var searchText = ""

    var selectedCardType: CardType?

    var selectedTags: Set<CompetitiveTag> = []

    /// Regulation-mark format restriction. Defaults to `.all` (no
    /// restriction) so Search behaves exactly as before until the user
    /// picks Standard-only or Expanded in the filter sheet; the profile's
    /// competitive format is deliberately not preselected.
    var selectedFormatFilter: CardFormatFilter = .all

    private(set) var results: [PokemonCard] = []
    private(set) var totalCardResults = 0
    private(set) var expansionResults: [CardSet] = []
    private(set) var totalExpansionResults = 0
    /// Unified sections (decks / Pokédex / personal tournaments) beside
    /// the card and expansion results.
    private(set) var globalResults = GlobalSearchUseCase.Results.empty
    /// True from the keystroke until its results publish, so the view
    /// shows a searching state instead of flashing "no results" while
    /// the debounce runs. Previous results stay visible meanwhile.
    private(set) var isSearching = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    var isCardResultsTruncated: Bool { totalCardResults > results.count }
    var isExpansionResultsTruncated: Bool { totalExpansionResults > expansionResults.count }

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
    private var searchIndex: [PokemonCard.ID: CardSearchIndex] = [:]
    /// Pre-folded expansion/global indexes, built once at load off the
    /// main actor: a keystroke never folds a name.
    private var cardSetIndex = FilterCardSetsUseCase.Index(sets: [])
    private var globalIndex = GlobalSearchUseCase.Index(decks: [], species: [], events: [])
    /// Monotonic search generation: only the latest `updateResults`
    /// may publish or clear `isSearching`, even if an older task was
    /// not cancelled (typing back to the same text included).
    private var searchGeneration = 0

    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository?
    private let userProfileRepository: (any UserProfileRepository)?
    private let buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase
    private let banListRepository: (any BanListRepository)?
    private let deckRepository: DeckRepository?
    private let personalEventRepository: PersonalEventRepository?
    private let debounceDuration: Duration
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        buildCardSearchIndexUseCase: BuildCardSearchIndexUseCase = BuildCardSearchIndexUseCase(),
        banListRepository: (any BanListRepository)? = nil,
        deckRepository: DeckRepository? = nil,
        personalEventRepository: PersonalEventRepository? = nil,
        debounceDuration: Duration = .milliseconds(180),
        logger: AppLogger? = nil
    ) {
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.userProfileRepository = userProfileRepository
        self.buildCardSearchIndexUseCase = buildCardSearchIndexUseCase
        self.banListRepository = banListRepository
        self.deckRepository = deckRepository
        self.personalEventRepository = personalEventRepository
        self.debounceDuration = debounceDuration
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
            async let sets = loadSets()
            async let global = loadGlobalSections()
            let cards = try await cardRepository.cards()
            let built = try await Self.buildIndexes(
                cards: cards, useCase: buildCardSearchIndexUseCase, sets: sets, global: global,
                speciesLanguage: userProfileRepository?.load().cardLanguage.identifier
            )
            try Task.checkCancellation()
            allCards = cards
            searchIndex = built.cards
            cardSetIndex = built.sets
            globalIndex = built.global
            await updateResults(debounce: false)
        } catch is CancellationError {
            // Search disappeared before the index was ready.
        } catch {
            logger?.error("Failed loading search catalog: \(error)")
            errorMessage = L10n.Search.loadError
        }

        isLoading = false
    }

    private struct Indexes: Sendable {
        let cards: [PokemonCard.ID: CardSearchIndex]
        let sets: FilterCardSetsUseCase.Index
        let global: GlobalSearchUseCase.Index
    }

    private nonisolated static func buildIndexes(
        cards: [PokemonCard], useCase: BuildCardSearchIndexUseCase, sets: [CardSet],
        global: LoadedGlobalSections, speciesLanguage: String?
    ) async throws -> Indexes {
        let interval = PerformanceSignpost.begin("SearchIndexBuild")
        defer { PerformanceSignpost.end("SearchIndexBuild", interval) }
        let index = try await useCase.buildCancellable(cards: cards)
        let species = try BuildPokedexUseCase().executeCancellable(.init(
            cards: cards, speciesLanguageCode: speciesLanguage ?? Bundle.main.preferredLocalizations.first ?? "en"
        )).species
        return Indexes(
            cards: index,
            sets: .init(sets: sets),
            global: .init(decks: global.decks, species: species, events: global.events)
        )
    }

    private func loadSets() async -> [CardSet] {
        guard let cardSetRepository else { return [] }
        let language = userProfileRepository?.load().cardLanguage ?? .appDefault
        do {
            var sets = try await cardSetRepository.sets(language: language)
            if language != .japanese {
                sets += (try? await cardSetRepository.sets(language: .japanese)) ?? []
            }
            return sets
        } catch {
            // Cards still work; expansions just stay absent, logged honestly.
            logger?.warning("Failed loading expansions for search: \(error)")
            return []
        }
    }

    private struct LoadedGlobalSections: Sendable {
        let decks: [Deck]
        let events: [PersonalEvent]
    }

    /// Decks/events are decoration for global search: failures are logged
    /// and the card search keeps working, never blocked by them.
    private func loadGlobalSections() async -> LoadedGlobalSections {
        var decks: [Deck] = []
        var events: [PersonalEvent] = []
        if let deckRepository {
            do {
                decks = try await deckRepository.decks()
            } catch {
                logger?.warning("Failed loading decks for global search: \(error)")
            }
        }
        if let personalEventRepository {
            do {
                events = try await personalEventRepository.events()
            } catch {
                logger?.warning("Failed loading events for global search: \(error)")
            }
        }
        return LoadedGlobalSections(decks: decks, events: events)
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

    struct Criteria: Hashable, Sendable {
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

    /// Typed snapshot handed to the detached computation: everything the
    /// scan needs, nothing isolated to the main actor.
    private struct Computation: Sendable {
        let cards: [PokemonCard]
        let index: [PokemonCard.ID: CardSearchIndex]
        let cardSetIndex: FilterCardSetsUseCase.Index
        let globalIndex: GlobalSearchUseCase.Index
        let criteria: Criteria
        let banLists: FormatBanLists

        struct Output: Sendable {
            let cards: FilterCardsUseCase.Output
            let expansions: FilterCardSetsUseCase.Output
            let global: GlobalSearchUseCase.Results
        }

        /// All three sections in one background pass, each capped.
        /// `nil` means cancelled mid-scan: publish nothing.
        func run() -> Output? {
            let filter = CardFilter(
                query: criteria.text,
                cardTypes: criteria.type.map { Set([$0]) } ?? [],
                tags: criteria.tags,
                formatFilter: criteria.formatFilter
            )
            guard let cards = FilterCardsUseCase(banLists: banLists).execute(
                cards: cards, index: index, filter: filter,
                limit: SearchViewModel.cardResultsLimit
            ) else { return nil }
            guard let expansions = FilterCardSetsUseCase().execute(
                index: cardSetIndex, query: criteria.text,
                limit: SearchViewModel.expansionResultsLimit
            ) else { return nil }
            let global = GlobalSearchUseCase().execute(
                index: globalIndex, query: criteria.text,
                limitPerSection: SearchViewModel.globalResultsLimitPerSection
            )
            guard !Task.isCancelled else { return nil }
            return Output(cards: cards, expansions: expansions, global: global)
        }
    }

    func updateResults(debounce: Bool = true) async {
        searchGeneration += 1
        let generation = searchGeneration
        guard isSearchActive else {
            results = []
            totalCardResults = 0
            expansionResults = []
            totalExpansionResults = 0
            globalResults = .empty
            isSearching = false
            return
        }
        isSearching = true
        let request = criteria

        // Debounce first: no section (cards, expansions, global) does
        // any work per keystroke. The view's `.task(id: criteria)`
        // cancels this sleep when the next key lands.
        if debounce {
            do {
                try await Task.sleep(for: debounceDuration)
            } catch {
                finishSearch(generation: generation, request: request)
                return
            }
        }
        guard !Task.isCancelled, generation == searchGeneration, criteria == request else {
            finishSearch(generation: generation, request: request)
            return
        }

        let computation = Computation(
            cards: allCards,
            index: searchIndex,
            cardSetIndex: cardSetIndex,
            globalIndex: globalIndex,
            criteria: request,
            // Reloaded per query so a Settings import applies immediately.
            banLists: banListRepository?.banLists ?? .empty
        )
        // Detached for the scan, but cancellation of this task (next
        // keystroke) propagates into it: the use cases bail mid-scan
        // instead of finishing work nobody will publish.
        let detached = Task.detached(priority: .userInitiated) { computation.run() }
        let filterState = PerformanceSignpost.begin("SearchFilter")
        let output = await withTaskCancellationHandler {
            await detached.value
        } onCancel: {
            detached.cancel()
        }
        PerformanceSignpost.end("SearchFilter", filterState)

        guard let output, !Task.isCancelled,
              generation == searchGeneration, criteria == request
        else {
            finishSearch(generation: generation, request: request)
            return
        }
        // One atomic publish: sections never show different keystrokes.
        results = output.cards.cards
        totalCardResults = output.cards.totalCount
        expansionResults = output.expansions.sets
        totalExpansionResults = output.expansions.totalCount
        globalResults = output.global
        isSearching = false
    }

    /// Clears `isSearching` only when this search truly ended. If a
    /// newer keystroke already superseded it, the successor owns the
    /// flag and clearing here would flash the no-results state.
    private func finishSearch(generation: Int, request: Criteria) {
        if generation == searchGeneration, criteria == request {
            isSearching = false
        }
    }
}
