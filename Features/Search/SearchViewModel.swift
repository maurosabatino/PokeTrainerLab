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

    var searchText = "" {
        didSet { if searchText != oldValue { resultLimit = Self.cardResultsLimit } }
    }

    /// A link from a card fixes the artist identity; ordinary text/format
    /// filters then refine only that artist's cards. Pages are incremental.
    let illustrator: String?
    private(set) var resultLimit = SearchViewModel.cardResultsLimit

    var selectedCardType: CardType?

    var selectedTags: Set<CompetitiveTag> = []

    /// Regulation-mark format restriction. Defaults to `.all` (no
    /// restriction) so Search behaves exactly as before until the user
    /// picks Standard-only or Expanded in the filter sheet; the profile's
    /// competitive format is deliberately not preselected.
    var selectedFormatFilter: CardFormatFilter = .all

    private(set) var printingResults: [CatalogPrintingSlot] = []
    var results: [PokemonCard] { printingResults.map(\.representative) }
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

    var isCardResultsTruncated: Bool { totalCardResults > printingResults.count }
    var isExpansionResultsTruncated: Bool { totalExpansionResults > expansionResults.count }

    var hasActiveFilters: Bool {
        selectedCardType != nil || !selectedTags.isEmpty || selectedFormatFilter != .all
    }

    var activeFiltersCount: Int {
        (selectedCardType != nil ? 1 : 0) + selectedTags.count + (selectedFormatFilter != .all ? 1 : 0)
    }

    var isSearchActive: Bool {
        illustrator != nil || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasActiveFilters
    }

    @ObservationIgnored private var cardCatalog = CardSearchCatalog.empty
    /// Pre-folded expansion/global indexes, built off the main actor.
    @ObservationIgnored private var cardSetIndex = FilterCardSetsUseCase.Index(sets: [])
    @ObservationIgnored private var globalIndex = GlobalSearchUseCase.Index(decks: [], species: [], events: [])
    /// Monotonic search generation: only the latest `updateResults`
    /// may publish or clear `isSearching`, even if an older task was
    /// not cancelled (typing back to the same text included).
    private var searchGeneration = 0

    private let cardRepository: CardRepository
    private let cardSetRepository: CardSetRepository?
    private let userProfileRepository: (any UserProfileRepository)?
    private let banListRepository: (any BanListRepository)?
    private let deckRepository: DeckRepository?
    private let personalEventRepository: PersonalEventRepository?
    private let debounceDuration: Duration
    private let logger: AppLogger?

    init(
        cardRepository: CardRepository,
        cardSetRepository: CardSetRepository? = nil,
        userProfileRepository: (any UserProfileRepository)? = nil,
        banListRepository: (any BanListRepository)? = nil,
        deckRepository: DeckRepository? = nil,
        personalEventRepository: PersonalEventRepository? = nil,
        debounceDuration: Duration = .milliseconds(180),
        logger: AppLogger? = nil,
        illustrator: String? = nil
    ) {
        self.illustrator = illustrator.flatMap { $0.normalizedForSearch.isEmpty ? nil : $0 }
        self.cardRepository = cardRepository
        self.cardSetRepository = cardSetRepository
        self.userProfileRepository = userProfileRepository
        self.banListRepository = banListRepository
        self.deckRepository = deckRepository
        self.personalEventRepository = personalEventRepository
        self.debounceDuration = debounceDuration
        self.logger = logger
    }

    func load() async {
        guard cardCatalog.cards.isEmpty, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            if let illustrator {
                cardCatalog = try await Self.loadArtistCatalog(from: cardRepository, illustrator: illustrator)
                try Task.checkCancellation()
                await updateResults(debounce: false)
                return
            }

            // The common case of opening an expansion or deck by name
            // should not wait for the full gameplay-text card index.
            async let catalog = Self.loadCatalog(from: cardRepository)
            async let sets = loadSets()
            async let global = loadGlobalSections()
            let sections = await global
            let quickIndexes = await Self.buildQuickIndexes(sets: sets, global: sections)
            try Task.checkCancellation()
            cardSetIndex = quickIndexes.sets
            globalIndex = quickIndexes.global
            await updateResults(debounce: false)

            let loaded = try await catalog
            try Task.checkCancellation()
            cardCatalog = loaded
            await updateResults(debounce: false)

            // Grouping every printing for each species is secondary
            // even to the card rows. Publish those first.
            let language = userProfileRepository?.load().cardLanguage.identifier
                ?? Bundle.main.preferredLocalizations.first ?? "en"
            let speciesIndex = try await Self.buildSpeciesIndex(
                cards: loaded.cards, global: sections, speciesLanguageCode: language
            )
            try Task.checkCancellation()
            globalIndex = speciesIndex
            await updateResults(debounce: false)
        } catch is CancellationError {
            // A reopened sheet gets its own load, never partial results
            // from a search whose view disappeared.
            cardCatalog = .empty
        } catch {
            logger?.error("Failed loading search catalog: \(error)")
            errorMessage = L10n.Search.loadError
        }
    }

    private nonisolated static func loadCatalog(from repository: any CardRepository) async throws -> CardSearchCatalog {
        let interval = PerformanceSignpost.begin("SearchIndexBuild")
        defer { PerformanceSignpost.end("SearchIndexBuild", interval) }
        return try await repository.searchCatalog()
    }

    /// Scan lightweight summaries once, then decode only exact artist rows.
    /// Keep composite identities when the same storage ID spans languages.
    private nonisolated static func loadArtistCatalog(
        from repository: any CardRepository, illustrator: String
    ) async throws -> CardSearchCatalog {
        let normalized = illustrator.normalizedForSearch
        let summaries = try await repository.cardSummaries()
        let credited = summaries.filter { $0.illustrator?.normalizedForSearch == normalized }
        try Task.checkCancellation()
        guard !credited.isEmpty else { return .empty }
        // Metadata can omit the artist on a finish row. Keep only uncredited
        // siblings of a positively identified printing, never another artist.
        let identities = Set(credited.map(CatalogPrintingIdentity.init(summary:)))
        func eligibleCredit(_ value: String?) -> Bool {
            let credit = value?.normalizedForSearch ?? ""
            return credit.isEmpty || credit == normalized
        }
        let matches = summaries.filter { summary in
            identities.contains(CatalogPrintingIdentity(summary: summary)) && eligibleCredit(summary.illustrator)
        }
        let cards = try await repository.cards(
            variantIDs: Set(matches.map(\.id)), deckLimitIDs: [], functionalCardIDs: []
        )
        let selected = Set(matches.map { ArtistPrinting(id: $0.id, language: $0.language) })
        let exact = cards.filter { card in
            selected.contains(ArtistPrinting(id: card.id, language: card.language)) && eligibleCredit(card.illustrator)
        }
            .sorted { lhs, rhs in
                if lhs.setCode != rhs.setCode { return lhs.setCode < rhs.setCode }
                if lhs.collectorNumber.numeric != rhs.collectorNumber.numeric {
                    return (lhs.collectorNumber.numeric ?? Int.max) < (rhs.collectorNumber.numeric ?? Int.max)
                }
                if lhs.id != rhs.id { return lhs.id < rhs.id }
                return lhs.language.identifier < rhs.language.identifier
            }
        let index = try await BuildCardSearchIndexUseCase().buildCancellable(cards: exact)
        return CardSearchCatalog(cards: exact, index: index)
    }

    private struct ArtistPrinting: Hashable, Sendable {
        let id: String
        let language: CardLanguage
    }

    private nonisolated static func buildQuickIndexes(
        sets: [CardSet], global: LoadedGlobalSections
    ) async -> (sets: FilterCardSetsUseCase.Index, global: GlobalSearchUseCase.Index) {
        (.init(sets: sets), .init(decks: global.decks, species: [], events: global.events))
    }

    private nonisolated static func buildSpeciesIndex(
        cards: [PokemonCard], global: LoadedGlobalSections, speciesLanguageCode: String
    ) async throws -> GlobalSearchUseCase.Index {
        let species = try BuildPokedexUseCase().executeCancellable(
            .init(cards: cards, speciesLanguageCode: speciesLanguageCode)
        ).species
        return .init(decks: global.decks, species: species, events: global.events)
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
        resultLimit = Self.cardResultsLimit
        selectedCardType = type
    }

    func toggleTag(_ tag: CompetitiveTag) {
        resultLimit = Self.cardResultsLimit
        if selectedTags.contains(tag) {
            selectedTags.remove(tag)
        } else {
            selectedTags.insert(tag)
        }
    }

    func selectFormatFilter(_ formatFilter: CardFormatFilter) {
        resultLimit = Self.cardResultsLimit
        selectedFormatFilter = formatFilter
    }

    func resetFilters() {
        resultLimit = Self.cardResultsLimit
        selectedCardType = nil
        selectedTags = []
        selectedFormatFilter = .all
    }

    func showMoreArtistResults() {
        guard illustrator != nil, isCardResultsTruncated else { return }
        resultLimit = min(totalCardResults, resultLimit + Self.cardResultsLimit)
    }

    struct Criteria: Hashable, Sendable {
        let text: String
        let type: CardType?
        let tags: Set<CompetitiveTag>
        let formatFilter: CardFormatFilter
        let limit: Int
    }

    var criteria: Criteria {
        Criteria(
            text: searchText,
            type: selectedCardType,
            tags: selectedTags,
            formatFilter: selectedFormatFilter,
            limit: resultLimit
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
            let cards: FilterCardsUseCase.PrintingOutput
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
            guard let cards = FilterCardsUseCase(banLists: banLists).executeGrouped(
                cards: cards, index: index, filter: filter,
                limit: criteria.limit
            ) else { return nil }
            guard let expansions = FilterCardSetsUseCase().execute(
                index: cardSetIndex, query: criteria.text,
                limit: SearchViewModel.expansionResultsLimit, groupFamilies: true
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
            printingResults = []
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
            cards: cardCatalog.cards,
            index: cardCatalog.index,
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
        printingResults = output.cards.slots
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
