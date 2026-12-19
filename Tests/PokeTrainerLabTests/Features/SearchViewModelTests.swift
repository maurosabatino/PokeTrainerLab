import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

/// Search pre-debounce (performance audit 2026-12-19): no section may
/// compute or publish before the debounce elapses, a cancelled or
/// superseded keystroke publishes nothing, and broad queries are capped
/// with their totals declared.
@MainActor
final class SearchViewModelTests: XCTestCase {
    func test_noSectionPublishesBeforeDebounce_andCancellationPublishesNothing() async throws {
        let model = makeModel(debounce: .seconds(30))
        await model.load()
        model.searchText = "pineco"

        let search = Task { await model.updateResults() }
        try await waitUntil { model.isSearching }

        // Cards, expansions and global sections all wait for the debounce.
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertTrue(model.expansionResults.isEmpty)
        XCTAssertTrue(model.globalResults.isEmpty)
        XCTAssertEqual(model.totalCardResults, 0)

        search.cancel()
        await search.value
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertTrue(model.expansionResults.isEmpty)
        XCTAssertTrue(model.globalResults.isEmpty)
        XCTAssertFalse(model.isSearching)
    }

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

        XCTAssertTrue(model.results.isEmpty)
        XCTAssertEqual(model.totalCardResults, 0)
        XCTAssertFalse(model.isSearching)
    }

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

        XCTAssertEqual(model.results.count, SearchViewModel.cardResultsLimit)
        XCTAssertEqual(model.totalCardResults, 250)
        XCTAssertTrue(model.isCardResultsTruncated)
        XCTAssertEqual(model.expansionResults.count, SearchViewModel.expansionResultsLimit)
        XCTAssertEqual(model.totalExpansionResults, 30)
        XCTAssertTrue(model.isExpansionResultsTruncated)
        XCTAssertEqual(model.globalResults.decks.map(\.name), ["Pineco deck"])
        XCTAssertFalse(model.isSearching)

        model.searchText = ""
        await model.updateResults(debounce: false)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertEqual(model.totalCardResults, 0)
        XCTAssertEqual(model.totalExpansionResults, 0)
        XCTAssertTrue(model.globalResults.isEmpty)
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
        XCTAssertTrue(condition())
    }

    private func makeCard(id: String, name: String) -> PokemonCard {
        PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: id, deckLimitID: id,
                localizedNameKey: id, archetypeID: id
            ),
            name: name, cardType: .pokemon, language: .english, setCode: "sv01",
            collectorNumber: CollectorNumber(full: "001", numerator: "001", denominator: "", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil)
        )
    }

    private func makeSet(id: String, name: String, sortOrder: Int) -> CardSet {
        CardSet(
            id: id, code: "sv\(id)", name: name, abbreviation: "PS\(id)",
            language: .english, recordsCount: 100, seriesID: "s", sortOrder: sortOrder
        )
    }
}

private struct StubCardRepository: CardRepository {
    let cards: [PokemonCard]

    func cards() async throws -> [PokemonCard] { cards }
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

    func sets(language _: CardLanguage) async throws -> [CardSet] { sets }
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
