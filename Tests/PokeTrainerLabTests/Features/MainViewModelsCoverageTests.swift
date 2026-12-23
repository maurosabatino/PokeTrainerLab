import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

/// Coverage for the main ViewModels that had no tests: Pokédex,
/// tournament browser/results, metagame, decks list. Fakes are typed
/// structs/classes (no closure-parameterized logic), no live network.
@MainActor
final class MainViewModelsCoverageTests: XCTestCase {
    private enum StubError: Error { case offline }

    // MARK: - Pokédex

    private struct CardStub: CardRepository {
        let stored: [PokemonCard]
        var failing = false

        func cards() async throws -> [PokemonCard] {
            if failing { throw StubError.offline }
            return stored
        }

        func cards(set _: CardSet) async throws -> [PokemonCard] { stored }
        func card(id _: PokemonCard.ID, language _: CardLanguage) async throws -> PokemonCard {
            stored[0]
        }

        func cards(matchingDeckLimitID _: String, language _: CardLanguage) async throws -> [PokemonCard] {
            stored
        }

        func cards(matchingName _: String, language _: CardLanguage) async throws -> [PokemonCard] {
            stored
        }

        func cards(
            setAbbreviation _: String, collectorNumber _: String, language _: CardLanguage
        ) async throws -> [PokemonCard] { stored }
    }

    private struct OwnershipStub: CardOwnershipRepository {
        let stored: [CardOwnership]

        func ownerships() async throws -> [CardOwnership] { stored }
        func ownership(for variantID: String) async throws -> CardOwnership? {
            stored.first { $0.variantID == variantID }
        }

        func save(_ ownership: CardOwnership) async throws {}
        func deleteOwnership(for variantID: String) async throws {}
    }

    private func pokemon(id: String, name: String, dexID: Int) -> PokemonCard {
        PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: name.lowercased(),
                deckLimitID: name.lowercased(), localizedNameKey: name.lowercased()
            ),
            name: name, cardType: .pokemon, language: .english, setCode: "sv01",
            collectorNumber: CollectorNumber(full: "001", numerator: "001", denominator: "198", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil),
            pokemonDetails: PokemonDetails(stage: "Basic", hp: 60, retreatCost: 1, dexIDs: [dexID])
        )
    }

    func testPokedexLoadBuildsSpeciesAndSumsDuplicateOwnership() async {
        let card = pokemon(id: "sv01-001", name: "Bulbasaur", dexID: 1)
        let model = PokedexViewModel(
            cardRepository: CardStub(stored: [card]),
            cardOwnershipRepository: OwnershipStub(stored: [
                CardOwnership(variantID: card.id, copiesCount: 2),
                CardOwnership(variantID: card.id, copiesCount: 3)
            ]),
            preferredLanguage: .english
        )
        await model.load()
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.catalog?.species.map(\.dexID), [1])
        XCTAssertEqual(model.visibleSpecies.first?.ownedCopies, 5)
        XCTAssertEqual(model.species(dexID: 1)?.displayName, "Bulbasaur")
        XCTAssertNil(model.species(dexID: 999))
    }

    func testPokedexLoadFailureSurfacesErrorAndStaysRetryable() async {
        let model = PokedexViewModel(cardRepository: CardStub(stored: [], failing: true))
        await model.load()
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(model.catalog)
        XCTAssertFalse(model.isLoading)
    }

    private final class ExpansionPreferencesSpy: ExpansionViewPreferencesStore {
        var value = ExpansionViewPreferences(displayMode: .master, sortMode: .name)
        private(set) var writes = 0
        func load() -> ExpansionViewPreferences { value }
        func save(_ preferences: ExpansionViewPreferences) { writes += 1; value = preferences }
    }

    func testExpansionInitializationRestoresPreferencesWithoutWriting() {
        let preferences = ExpansionPreferencesSpy()
        let set = CardSet(id: "fixture", code: "fixture", name: "Fixture", abbreviation: "FX",
                          language: .english, recordsCount: 0, seriesID: "fx", sortOrder: 0)
        let model = ExpansionViewModel(set: set, cardRepository: CardStub(stored: []), preferencesStore: preferences)
        XCTAssertEqual(model.displayMode, .master)
        XCTAssertEqual(model.sortMode, .name)
        XCTAssertEqual(preferences.writes, 0)
        model.displayMode = .master
        XCTAssertEqual(preferences.writes, 0)
        model.displayMode = .regular
        XCTAssertEqual(preferences.writes, 1)
    }

    func testExpansionLatestFilterWinsAndBinderKeepsEveryPocket() async {
        let weedle = pokemon(id: "sv01-013", name: "Weedle", dexID: 13)
        let kakuna = pokemon(id: "sv01-014", name: "Kakuna", dexID: 14)
        let set = CardSet(
            id: "sv01", code: "sv01", name: "Fixture", abbreviation: "SVI",
            language: .english, recordsCount: 2, seriesID: "sv", sortOrder: 0
        )
        let ownership = CardOwnership(variantID: weedle.id, copiesCount: 2)
        let model = ExpansionViewModel(
            set: set,
            cardRepository: CardStub(stored: [weedle, kakuna]),
            cardOwnershipRepository: OwnershipStub(stored: [ownership])
        )
        XCTAssertFalse(model.canShowStats)
        XCTAssertNil(model.makeStatsRoute())
        await model.load()
        XCTAssertEqual(model.binderSlots.count, 2)
        XCTAssertEqual(model.binderOwnedIDs.count, 1)

        model.searchText = "weedle"
        let superseded = model.applyFilters(debounce: true)
        model.searchText = "kakuna"
        await model.applyFilters().value
        await superseded.value
        XCTAssertEqual(model.filteredCards.map(\.id), [kakuna.id])
        XCTAssertTrue(model.canShowStats)
        let route = model.makeStatsRoute()
        XCTAssertEqual(route?.setName, "Fixture")
        XCTAssertEqual(route?.stats.totalSlots, 2, "Statistics uses the whole expansion, not filtered results.")
        XCTAssertEqual(route?.stats.totalCopies, 2)
        XCTAssertEqual(model.binderVisibleIDs.count, 1)
        XCTAssertEqual(model.binderSlots.count, 2)

        await model.refreshOwnership()
        XCTAssertEqual(model.filteredCards.map(\.id), [kakuna.id])
        XCTAssertEqual(model.binderOwnedIDs.count, 1)

        model.searchText = ""
        model.ownershipFilter = .owned
        await model.applyFilters().value
        XCTAssertEqual(model.filteredSlots.map(\.representativeCard.id), [weedle.id])
    }

    // MARK: - Tournaments

    private final class TournamentStub: TournamentRepository, @unchecked Sendable {
        var pages: [Int: TournamentPage] = [:]
        var standingsByEvent: [String: [TournamentStanding]] = [:]
        var failing = false
        private(set) var requestedPages: [Int] = []

        func tournaments(format _: TournamentFormat, page: Int) async throws -> TournamentPage {
            requestedPages.append(page)
            if failing { throw StubError.offline }
            return pages[page] ?? TournamentPage(events: [], hasMore: false)
        }

        func standings(tournamentID: Tournament.ID) async throws -> [TournamentStanding] {
            if failing { throw StubError.offline }
            return standingsByEvent[tournamentID] ?? []
        }
    }

    private func tournament(id: String, players: Int = 8) -> Tournament {
        Tournament(
            id: id, name: "Event \(id)",
            date: Date(timeIntervalSince1970: 1_767_225_600), players: players
        )
    }

    func testTournamentBrowserPaginatesAndDeduplicates() async {
        let stub = TournamentStub()
        stub.pages = [
            1: TournamentPage(events: [tournament(id: "a"), tournament(id: "b")], hasMore: true),
            2: TournamentPage(events: [tournament(id: "b"), tournament(id: "c")], hasMore: false)
        ]
        let model = TournamentBrowserViewModel(repository: stub, logger: nil)
        await model.loadNextPage()
        await model.loadNextPage()
        XCTAssertEqual(model.events.map(\.id), ["a", "b", "c"])
        XCTAssertFalse(model.hasMore)
        await model.loadNextPage()
        XCTAssertEqual(stub.requestedPages, [1, 2])
    }

    func testTournamentBrowserFailureSurfacesError() async {
        let stub = TournamentStub()
        stub.failing = true
        let model = TournamentBrowserViewModel(repository: stub, logger: nil)
        await model.loadNextPage()
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(model.events.isEmpty)
        XCTAssertFalse(model.isLoading)
    }

    func testTournamentResultsDropsUnplacedStandings() async {
        let stub = TournamentStub()
        stub.standingsByEvent["a"] = [
            TournamentStanding(
                id: "1", playerName: "One", placing: 1,
                archetypeID: nil, archetypeName: nil, record: nil
            ),
            TournamentStanding(
                id: "2", playerName: "Two", placing: nil,
                archetypeID: nil, archetypeName: nil, record: nil
            )
        ]
        let model = TournamentResultsViewModel(repository: stub, logger: nil)
        await model.load(event: tournament(id: "a"))
        XCTAssertEqual(model.standings.map(\.id), ["1"])
        XCTAssertTrue(model.loaded)
    }

    func testMetagameWithNoRecentEventsLoadsEmptySnapshot() async {
        let stub = TournamentStub()
        stub.pages = [1: TournamentPage(events: [], hasMore: false)]
        let model = MetagameViewModel(repository: stub, matchupRepository: nil, logger: nil)
        await model.load(deckID: nil, now: Date(timeIntervalSince1970: 1_767_225_600))
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.snapshot?.eventCount, 0)
        XCTAssertFalse(model.isLoading)
    }

    // MARK: - Decks

    private final class DeckStub: DeckRepository, @unchecked Sendable {
        var stored: [Deck] = []
        var failing = false

        func decks() async throws -> [Deck] {
            if failing { throw StubError.offline }
            return stored
        }

        func deck(id: Deck.ID) async throws -> Deck? { stored.first { $0.id == id } }

        func save(_ deck: Deck) async throws {
            if failing { throw StubError.offline }
            stored.removeAll { $0.id == deck.id }
            stored.append(deck)
        }

        func delete(id: Deck.ID) async throws {
            if failing { throw StubError.offline }
            stored.removeAll { $0.id == id }
        }
    }

    func testDecksCreateTrimsNameRejectsBlankAndDeletes() async {
        let stub = DeckStub()
        let model = DecksViewModel(deckRepository: stub)
        let blank = await model.createDeck(name: "   ")
        XCTAssertNil(blank)
        let created = await model.createDeck(name: "  Dragapult  ")
        XCTAssertEqual(created?.name, "Dragapult")
        XCTAssertEqual(model.decks.map(\.name), ["Dragapult"])
        if let created { await model.delete(deck: created) }
        XCTAssertTrue(model.decks.isEmpty)
    }

    func testDecksLoadFailureSurfacesError() async {
        let stub = DeckStub()
        stub.failing = true
        let model = DecksViewModel(deckRepository: stub)
        await model.load()
        XCTAssertNotNil(model.errorMessage)
        XCTAssertFalse(model.isLoading)
    }
}
