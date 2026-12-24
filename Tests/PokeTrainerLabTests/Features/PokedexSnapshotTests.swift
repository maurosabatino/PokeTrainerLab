import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

/// Launch snapshot for the Pokédex: summary-only species persisted to
/// a capped atomic JSON file, shown instantly at view-model init, then
/// replaced (and re-saved) by the background full-catalog refresh.
/// Typed stubs, temp-directory store, no live data.
@MainActor
@Suite(.serialized)
final class PokedexSnapshotTests {
    private enum StubError: Error { case offline }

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

    private func pokemon(
        id: String, name: String, number: String, dexIDs: [Int]
    ) -> PokemonCard {
        PokemonCard(
            id: id,
            identity: CardIdentity(
                variantID: id, functionalCardID: name.lowercased(),
                deckLimitID: name.lowercased(), localizedNameKey: name.lowercased()
            ),
            name: name, cardType: .pokemon, language: .english, setCode: "sv01",
            collectorNumber: CollectorNumber(
                full: number, numerator: number, denominator: "198", numeric: Int(number)
            ),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex), images: CardImages(front: nil),
            pokemonDetails: PokemonDetails(stage: "Basic", hp: 60, retreatCost: 1, dexIDs: dexIDs)
        )
    }

    private func makeStore() -> (store: PokedexSnapshotStore, directory: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("pokedex-snapshot-tests-\(UUID().uuidString)", isDirectory: true)
        let store = PokedexSnapshotStore(
            fileURL: directory
                .appendingPathComponent("Pokedex", isDirectory: true)
                .appendingPathComponent("pokedex-snapshot.json")
        )
        return (store, directory)
    }

    /// Two Bulbasaur printings (one owned, 3 copies) + one card
    /// without a dex number.
    private func makeCatalog() -> PokedexCatalog {
        let first = pokemon(id: "sv01-001", name: "Bulbasaur", number: "001", dexIDs: [1])
        let second = pokemon(id: "sv01-002", name: "Bulbasaur ex", number: "002", dexIDs: [1])
        let noDex = pokemon(id: "sv01-003", name: "Mystery", number: "003", dexIDs: [])
        return BuildPokedexUseCase().execute(
            .init(cards: [first, second, noDex], ownedCopiesByVariantID: [first.id: 3])
        )
    }

    @Test
    func testSnapshotRoundtripKeepsSummaryCountsWithoutPrintings() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))
        let loaded = try #require(store.load(language: .english))

        #expect((loaded.version) == (PokedexSnapshot.currentVersion))
        #expect((loaded.pokemonCardsWithoutDexID) == 1)
        #expect((loaded.pokemonCardsTotal) == 3)
        let catalog = loaded.makeCatalog()
        let species = try #require(catalog.species(dexID: 1))
        #expect(species.isSummaryOnly)
        #expect(species.printings.isEmpty)
        #expect((species.displayName) == "Bulbasaur")
        #expect(Set(species.searchableNames) == ["Bulbasaur", "Bulbasaur ex"])
        #expect((species.printingsCount) == 2)
        #expect((species.cardCount) == 2)
        #expect((species.ownedPrintingsCount) == 1)
        #expect((species.ownedCopies) == 3)
    }

    @Test
    func testSnapshotForAnotherLanguageIsStale() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))
        #expect((store.load(language: .appDefault)) == nil)
        #expect((store.load(language: .japanese)) == nil)
        #expect((store.load(language: nil)) == nil)
        #expect((store.load(language: .english)) != nil)
    }

    @Test
    func testSnapshotWithStaleVersionOrCorruptFileIsIgnored() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        let current = PokedexSnapshot(catalog: makeCatalog(), language: .english)
        let stale = PokedexSnapshot(
            version: PokedexSnapshot.currentVersion + 1,
            languageIdentifier: current.languageIdentifier,
            pokemonCardsWithoutDexID: current.pokemonCardsWithoutDexID,
            pokemonCardsTotal: current.pokemonCardsTotal,
            species: current.species
        )
        try store.save(stale)
        #expect((store.load(language: .english)) == nil)

        try Data("not json".utf8).write(to: store.fileURL)
        #expect((store.load(language: .english)) == nil)
    }

    @Test
    func testViewModelRefreshReplacesAndResavesSnapshot() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))

        // Fresh catalog: same species, ownership now 5 copies.
        let card = pokemon(id: "sv01-001", name: "Bulbasaur", number: "001", dexIDs: [1])
        let model = PokedexViewModel(
            cardRepository: CardStub(stored: [card]),
            cardOwnershipRepository: OwnershipStub(
                stored: [CardOwnership(variantID: card.id, copiesCount: 5)]
            ),
            preferredLanguage: .english,
            snapshotStore: store
        )

        // Initialization does not synchronously publish a disk snapshot.
        #expect((model.catalog) == nil)
        #expect(!(model.hasLoadedFreshCatalog))

        await model.load()

        #expect(!(model.isShowingSnapshot))
        #expect(model.hasLoadedFreshCatalog)
        #expect((model.errorMessage) == nil)
        let fresh = try #require(model.species(dexID: 1))
        #expect(!(fresh.isSummaryOnly))
        #expect((fresh.printings.count) == 1)
        #expect((fresh.ownedCopies) == 5)

        // Re-saved for the next launch with the fresh counts.
        let resaved = try #require(store.load(language: .english))
        #expect((resaved.species.first?.printingsCount) == 1)
        #expect((resaved.species.first?.ownedCopies) == 5)
    }

    @Test
    func testViewModelIgnoresStaleLanguageSnapshot() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))

        let model = PokedexViewModel(
            cardRepository: CardStub(stored: []),
            preferredLanguage: .appDefault,
            snapshotStore: store
        )
        await model.load()

        #expect(model.hasLoadedFreshCatalog)
        #expect(!(model.isShowingSnapshot))
        #expect(model.visibleSpecies.isEmpty)
    }

    @Test
    func testFailedRefreshKeepsSnapshotAndStaysRetryable() async throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))

        let model = PokedexViewModel(
            cardRepository: CardStub(stored: [], failing: true),
            preferredLanguage: .english,
            snapshotStore: store
        )
        await model.load()

        #expect(model.isShowingSnapshot)
        #expect(model.refreshFailed)
        #expect(!(model.hasLoadedFreshCatalog))
        #expect((model.errorMessage) == nil)
        #expect((model.visibleSpecies.map(\.dexID)) == [1])
    }
}
