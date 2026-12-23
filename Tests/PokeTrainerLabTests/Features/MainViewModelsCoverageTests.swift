import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

/// Coverage for the main ViewModels that had no tests: Pokédex,
/// tournament browser/results, metagame, decks list. Fakes are typed
/// structs/classes (no closure-parameterized logic), no live network.
@MainActor
@Suite(.serialized)
final class MainViewModelsCoverageTests {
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

    @Test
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
        #expect((model.errorMessage) == nil)
        #expect((model.catalog?.species.map(\.dexID)) == [1])
        #expect((model.visibleSpecies.first?.ownedCopies) == 5)
        #expect((model.species(dexID: 1)?.displayName) == "Bulbasaur")
        #expect((model.species(dexID: 999)) == nil)
    }

    @Test
    func testPokedexLoadFailureSurfacesErrorAndStaysRetryable() async {
        let model = PokedexViewModel(cardRepository: CardStub(stored: [], failing: true))
        await model.load()
        #expect((model.errorMessage) != nil)
        #expect((model.catalog) == nil)
        #expect(!(model.isLoading))
    }

    private final class ExpansionPreferencesSpy: ExpansionViewPreferencesStore {
        var value = ExpansionViewPreferences(displayMode: .master, sortMode: .name, ownershipFilter: .missing)
        private(set) var writes = 0
        func load() -> ExpansionViewPreferences { value }
        func save(_ preferences: ExpansionViewPreferences) { writes += 1; value = preferences }
    }

    @Test
    func testExpansionInitializationRestoresPreferencesWithoutWriting() {
        let preferences = ExpansionPreferencesSpy()
        let set = CardSet(id: "fixture", code: "fixture", name: "Fixture", abbreviation: "FX",
                          language: .english, recordsCount: 0, seriesID: "fx", sortOrder: 0)
        let model = ExpansionViewModel(set: set, cardRepository: CardStub(stored: []), preferencesStore: preferences)
        #expect((model.displayMode) == .master)
        #expect((model.sortMode) == .name)
        #expect(model.ownershipFilter == .missing)
        #expect((preferences.writes) == 0)
        model.displayMode = .master
        #expect((preferences.writes) == 0)
        model.displayMode = .regular
        #expect((preferences.writes) == 1)
        model.ownershipFilter = .owned
        #expect(preferences.value.ownershipFilter == .owned)
        #expect(preferences.writes == 2)
        model.resetFilters()
        #expect(preferences.value.ownershipFilter == .all)
        #expect(preferences.writes == 3)
    }

    @Test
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
        #expect(!(model.canShowStats))
        #expect((model.makeStatsRoute()) == nil)
        await model.load()
        #expect((model.binderSlots.count) == 2)
        #expect((model.binderOwnedIDs.count) == 1)

        model.searchText = "weedle"
        let superseded = model.applyFilters(debounce: true)
        model.searchText = "kakuna"
        await model.applyFilters().value
        await superseded.value
        #expect((model.filteredCards.map(\.id)) == [kakuna.id])
        #expect(model.canShowStats)
        let route = model.makeStatsRoute()
        #expect((route?.setName) == "Fixture")
        #expect((route?.stats.totalSlots) == 2, Comment(rawValue: "Statistics uses the whole expansion, not filtered results."))
        #expect((route?.stats.totalCopies) == 2)
        #expect((model.binderVisibleIDs.count) == 1)
        #expect((model.binderSlots.count) == 2)

        await model.refreshOwnership()
        #expect((model.filteredCards.map(\.id)) == [kakuna.id])
        #expect((model.binderOwnedIDs.count) == 1)

        model.searchText = ""
        model.ownershipFilter = .owned
        await model.applyFilters().value
        #expect((model.filteredSlots.map(\.representativeCard.id)) == [weedle.id])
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

    @Test
    func testTournamentBrowserPaginatesAndDeduplicates() async {
        let stub = TournamentStub()
        stub.pages = [
            1: TournamentPage(events: [tournament(id: "a"), tournament(id: "b")], hasMore: true),
            2: TournamentPage(events: [tournament(id: "b"), tournament(id: "c")], hasMore: false)
        ]
        let model = TournamentBrowserViewModel(repository: stub, logger: nil)
        await model.loadNextPage()
        await model.loadNextPage()
        #expect((model.events.map(\.id)) == ["a", "b", "c"])
        #expect(!(model.hasMore))
        await model.loadNextPage()
        #expect((stub.requestedPages) == [1, 2])
    }

    @Test
    func testTournamentBrowserFailureSurfacesError() async {
        let stub = TournamentStub()
        stub.failing = true
        let model = TournamentBrowserViewModel(repository: stub, logger: nil)
        await model.loadNextPage()
        #expect((model.errorMessage) != nil)
        #expect(model.events.isEmpty)
        #expect(!(model.isLoading))
    }

    @Test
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
        #expect((model.standings.map(\.id)) == ["1"])
        #expect(model.loaded)
    }

    @Test
    func testMetagameWithNoRecentEventsLoadsEmptySnapshot() async {
        let stub = TournamentStub()
        stub.pages = [1: TournamentPage(events: [], hasMore: false)]
        let model = MetagameViewModel(repository: stub, matchupRepository: nil, logger: nil)
        await model.load(deckID: nil, now: Date(timeIntervalSince1970: 1_767_225_600))
        #expect((model.errorMessage) == nil)
        #expect((model.snapshot?.eventCount) == 0)
        #expect(!(model.isLoading))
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

    @Test
    func testDecksCreateTrimsNameRejectsBlankAndDeletes() async {
        let stub = DeckStub()
        let model = DecksViewModel(deckRepository: stub)
        let blank = await model.createDeck(name: "   ")
        #expect(blank == nil)
        let created = await model.createDeck(name: "  Dragapult  ")
        #expect((created?.name) == "Dragapult")
        #expect((model.decks.map(\.name)) == ["Dragapult"])
        if let created { await model.delete(deck: created) }
        #expect(model.decks.isEmpty)
    }

    @Test
    func testDecksLoadFailureSurfacesError() async {
        let stub = DeckStub()
        stub.failing = true
        let model = DecksViewModel(deckRepository: stub)
        await model.load()
        #expect((model.errorMessage) != nil)
        #expect(!(model.isLoading))
    }
}
