import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLab

/// Search pre-debounce (performance audit 2026-12-19): no section may
/// compute or publish before the debounce elapses, a cancelled or
/// superseded keystroke publishes nothing, and broad queries are capped
/// with their totals declared.
@MainActor
@Suite(.serialized)
final class SearchViewModelTests {
    @Test
    func test_noSectionPublishesBeforeDebounce_andCancellationPublishesNothing() async throws {
        let model = makeModel(debounce: .seconds(30))
        await model.load()
        model.searchText = "pineco"

        let search = Task { await model.updateResults() }
        try await waitUntil { model.isSearching }

        // Cards, expansions and global sections all wait for the debounce.
        #expect(model.results.isEmpty)
        #expect(model.expansionResults.isEmpty)
        #expect(model.globalResults.isEmpty)
        #expect((model.totalCardResults) == 0)

        search.cancel()
        await search.value
        #expect(model.results.isEmpty)
        #expect(model.expansionResults.isEmpty)
        #expect(model.globalResults.isEmpty)
        #expect(!(model.isSearching))
    }

    @Test
    func test_supersededSearchNeverOverwritesTheLatestQuery() async throws {
        let model = makeModel(debounce: .milliseconds(200))
        await model.load()

        model.searchText = "pineco"
        let stale = Task { await model.updateResults() }
        try await waitUntil { model.isSearching }

        model.searchText = "zzzzzz"
        let latest = Task { await model.updateResults() }
        await stale.value
        await latest.value

        #expect(model.results.isEmpty)
        #expect((model.totalCardResults) == 0)
        #expect(!(model.isSearching))
    }

    @Test
    func test_broadQueryIsCappedWithTotalsDeclared() async {
        let cards = (0..<250).map { makeCard(id: "sv01-\($0)", name: "Pineco \($0)") }
        let sets = (0..<30).map { makeSet(id: "\($0)", name: "Pineco Set \($0)", sortOrder: $0) }
        let model = SearchViewModel(
            cardRepository: StubCardRepository(cards: cards),
            cardSetRepository: StubCardSetRepository(sets: sets),
            deckRepository: StubDeckRepository(decks: [Deck(name: "Pineco deck")])
        )
        await model.load()

        model.searchText = "pineco"
        await model.updateResults(debounce: false)

        #expect((model.results.count) == (SearchViewModel.cardResultsLimit))
        #expect((model.totalCardResults) == 250)
        #expect(model.isCardResultsTruncated)
        #expect((model.expansionResults.count) == (SearchViewModel.expansionResultsLimit))
        #expect((model.totalExpansionResults) == 30)
        #expect(model.isExpansionResultsTruncated)
        #expect((model.globalResults.decks.map(\.name)) == ["Pineco deck"])
        #expect(!(model.isSearching))

        model.searchText = ""
        await model.updateResults(debounce: false)
        #expect(model.results.isEmpty)
        #expect((model.totalCardResults) == 0)
        #expect((model.totalExpansionResults) == 0)
        #expect(model.globalResults.isEmpty)
    }

    @Test
    func test_expansionIsSearchableWhileCardCatalogLoads_thenMoveTextIsStillSearchable() async throws {
        let gate = CatalogGate()
        let card = makeCard(
            id: "sv01-001", name: "Pineco",
            rules: [.attack(CardAttack(name: "Éclat rare", text: "Scarta una carta."))]
        )
        let model = SearchViewModel(
            cardRepository: StubCardRepository(cards: [card], gate: gate),
            cardSetRepository: StubCardSetRepository(
                sets: [makeSet(id: "1", name: "Bosco Ombroso", sortOrder: 1)]
            )
        )
        model.searchText = "bosco"
        let load = Task { await model.load() }
        try await waitUntil { !model.expansionResults.isEmpty }
        let earlyResults = model.expansionResults.map(\.name)
        let wasLoading = model.isLoading
        let earlyCardResults = model.results
        model.searchText = "eclat rare"
        await model.updateResults(debounce: false)
        #expect(model.expansionResults.isEmpty)

        await gate.release()
        await load.value
        #expect(earlyResults == ["Bosco Ombroso"])
        #expect(wasLoading)
        #expect(earlyCardResults.isEmpty)
        #expect((model.results.map(\.id)) == [card.id])
        #expect(model.expansionResults.isEmpty)
        #expect(!(model.isLoading))
    }

    @Test
    func test_freeTextSearchIncludesIllustrator() async {
        let artistCard = makeCard(id: "1", name: "Volcarona", illustrator: "AKIRA EGAWA")
        let otherCard = makeCard(id: "2", name: "Rapidash", illustrator: "Mitsuhiro Arita")
        let model = SearchViewModel(
            cardRepository: StubCardRepository(cards: [artistCard, otherCard])
        )
        await model.load()
        model.searchText = "akira egawa"
        await model.updateResults(debounce: false)
        #expect(model.results.map(\.id) == [artistCard.id])
    }

    @Test
    func test_artistScopeIsExactAndRetainedAfterTextAndFilterReset() async {
        let first = makeCard(id: "1", name: "Volcarona", illustrator: "AKIRA EGAWA")
        let second = makeCard(id: "2", name: "Rapidash", illustrator: "akira egawa")
        let prefix = makeCard(id: "3", name: "Volcarona", illustrator: "Akira Egawa Studio")
        let unrelated = makeCard(id: "4", name: "Akira Egawa", illustrator: "Other")
        let model = SearchViewModel(
            cardRepository: StubCardRepository(cards: [first, second, prefix, unrelated]),
            illustrator: "  Akira Egawa  "
        )
        await model.load()
        #expect(model.isSearchActive)
        #expect(model.results.map(\.id) == ["1", "2"])
        #expect(model.expansionResults.isEmpty)
        #expect(model.globalResults.isEmpty)
        model.searchText = "volcarona"
        await model.updateResults(debounce: false)
        #expect(model.results.map(\.id) == ["1"])
        model.searchText = ""
        model.selectCardType(.trainer)
        await model.updateResults(debounce: false)
        #expect(model.results.isEmpty)
        model.resetFilters()
        await model.updateResults(debounce: false)
        #expect(model.results.map(\.id) == ["1", "2"])
    }

    @Test
    func test_artistScopeKeepsOnlyMatchingLanguageWhenStorageIDsOverlap() async {
        let credited = makeCard(id: "same", name: "Volcarona", illustrator: "Akira ÉGawa", language: .italian)
        let unrelated = makeCard(id: "same", name: "Volcarona", illustrator: "Other", language: .english)
        let variant = makeCard(id: "same-reverse", name: "Volcarona", illustrator: "AKIRA EGAWA", language: .italian)
        let model = SearchViewModel(
            cardRepository: StubCardRepository(cards: [credited, unrelated, variant]), illustrator: "akira egawa"
        )
        await model.load()
        #expect(model.results.map(\.id) == ["same", "same-reverse"])
        #expect(model.results.allSatisfy { $0.language == .italian })
    }

    @Test
    func test_artistScopeGroupsPhysicalVariantsButNotDistinctLanguages() async {
        let base = makeCard(id: "base", name: "Pineco", illustrator: "Jiro Sasumo", language: .italian,
                            functionalCardID: "same")
        let reverse = makeCard(id: "reverse", name: "Pineco", illustrator: "JIRO SASUMO", language: .italian,
                               functionalCardID: "same", foil: CardFoil(type: "reverse"))
        let english = makeCard(id: "english", name: "Pineco", illustrator: "Jiro Sasumo", language: .english,
                               functionalCardID: "same")
        let uncredited = makeCard(id: "uncredited", name: "Pineco", language: .italian,
                                  functionalCardID: "same", foil: CardFoil(type: "holo"))
        let otherArtist = makeCard(id: "other", name: "Pineco", illustrator: "Other", language: .italian,
                                   functionalCardID: "same", foil: CardFoil(type: "holo"))
        let model = SearchViewModel(cardRepository: StubCardRepository(cards: [base, reverse, english, uncredited, otherArtist]), illustrator: "Jiro Sasumo")
        await model.load()
        #expect(model.totalCardResults == 2)
        #expect(model.printingResults.count == 2)
        #expect(model.printingResults.first(where: { $0.representative.language == .italian })?.variants.count == 3)
    }

    @Test
    func test_artistScopePaginatesAllMatchesAndResetsPageOnRefinement() async {
        let cards = (0..<450).map { makeCard(id: "\($0)", name: "Pineco \($0)", illustrator: "Arita") }
        let model = SearchViewModel(cardRepository: StubCardRepository(cards: cards), illustrator: "arita")
        await model.load()
        #expect(model.results.count == 200)
        #expect(model.totalCardResults == 450)
        model.showMoreArtistResults()
        await model.updateResults(debounce: false)
        #expect(model.results.count == 400)
        model.showMoreArtistResults()
        await model.updateResults(debounce: false)
        #expect(model.results.count == 450)
        #expect(!model.isCardResultsTruncated)
        model.searchText = "pineco"
        await model.updateResults(debounce: false)
        #expect(model.results.count == 200)
    }

    // MARK: - Fixtures

    private func makeModel(debounce: Duration) -> SearchViewModel {
        SearchViewModel(
            cardRepository: StubCardRepository(cards: [makeCard(id: "sv01-001", name: "Pineco")]),
            cardSetRepository: StubCardSetRepository(
                sets: [makeSet(id: "1", name: "Pineco Set", sortOrder: 1)]
            ),
            deckRepository: StubDeckRepository(decks: [Deck(name: "Pineco deck")]),
            debounceDuration: debounce
        )
    }

    /// Bounded wait for the search task to reach its debounce; the
    /// assertions after it do not depend on wall-clock timing.
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(condition())
    }

    private func makeCard(
        id: String, name: String, illustrator: String? = nil,
        language: CardLanguage = .english, functionalCardID: String? = nil, foil: CardFoil? = nil,
        rules: [CardRuleBlock] = []
    ) -> PokemonCard {
        PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: functionalCardID ?? id, deckLimitID: id,
                localizedNameKey: id, archetypeID: id
            ),
            name: name, cardType: .pokemon, language: language, setCode: "sv01",
            collectorNumber: CollectorNumber(full: "001", numerator: "001", denominator: "", numeric: 1),
            illustrator: illustrator, foil: foil,
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil), rules: rules
        )
    }

    private func makeSet(id: String, name: String, sortOrder: Int) -> CardSet {
        CardSet(
            id: id, code: "sv\(id)", name: name, abbreviation: "PS\(id)",
            language: .appDefault, recordsCount: 100, seriesID: "s", sortOrder: sortOrder
        )
    }
}

private struct StubCardRepository: CardRepository {
    let cards: [PokemonCard]
    var gate: CatalogGate?

    func cards() async throws -> [PokemonCard] {
        await gate?.wait()
        return cards
    }
    func cards(set _: CardSet) async throws -> [PokemonCard] { cards }
    func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
        cards[0]
    }
    func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        cards
    }
    func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] {
        cards
    }
    func cards(
        setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage
    ) async throws -> [PokemonCard] {
        cards
    }
}

private struct StubCardSetRepository: CardSetRepository {
    let sets: [CardSet]

    func sets(language: CardLanguage) async throws -> [CardSet] { sets.filter { $0.language == language } }
    func setsBySeries(language _: CardLanguage) async throws -> [(Series, [CardSet])] { [] }
}

private struct StubDeckRepository: DeckRepository {
    let decks: [Deck]

    func decks() async throws -> [Deck] { decks }
    func deck(id _: Deck.ID) async throws -> Deck? { decks.first }
    func save(_: Deck) async throws {}
    func saveAll(_: [Deck]) async throws {}
    func delete(id _: Deck.ID) async throws {}
    func deleteAll(ids _: [Deck.ID]) async throws {}
}

private actor CatalogGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { continuation = $0 }
    }

    func release() {
        isOpen = true
        continuation?.resume()
        continuation = nil
    }
}
