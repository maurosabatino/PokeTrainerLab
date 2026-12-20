import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

/// Launch snapshot for the Pokédex: summary-only species persisted to
/// a capped atomic JSON file, shown instantly at view-model init, then
/// replaced (and re-saved) by the background full-catalog refresh.
/// Typed stubs, temp-directory store, no live data.
@MainActor
final class PokedexSnapshotTests: XCTestCase {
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

    func testSnapshotRoundtripKeepsSummaryCountsWithoutPrintings() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))
        let loaded = try XCTUnwrap(store.load(language: .english))

        XCTAssertEqual(loaded.version, PokedexSnapshot.currentVersion)
        XCTAssertEqual(loaded.pokemonCardsWithoutDexID, 1)
        XCTAssertEqual(loaded.pokemonCardsTotal, 3)
        let catalog = loaded.makeCatalog()
        let species = try XCTUnwrap(catalog.species(dexID: 1))
        XCTAssertTrue(species.isSummaryOnly)
        XCTAssertTrue(species.printings.isEmpty)
        XCTAssertEqual(species.displayName, "Bulbasaur")
        XCTAssertEqual(Set(species.searchableNames), ["Bulbasaur", "Bulbasaur ex"])
        XCTAssertEqual(species.printingsCount, 2)
        XCTAssertEqual(species.cardCount, 2)
        XCTAssertEqual(species.ownedPrintingsCount, 1)
        XCTAssertEqual(species.ownedCopies, 3)
    }

    func testSnapshotForAnotherLanguageIsStale() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }

        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))
        XCTAssertNil(store.load(language: .appDefault))
        XCTAssertNil(store.load(language: .japanese))
        XCTAssertNil(store.load(language: nil))
        XCTAssertNotNil(store.load(language: .english))
    }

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
        XCTAssertNil(store.load(language: .english))

        try Data("not json".utf8).write(to: store.fileURL)
        XCTAssertNil(store.load(language: .english))
    }

    func testViewModelShowsSnapshotInstantlyThenRefreshReplacesAndResaves() async throws {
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

        // Instant, before any load: snapshot counts, no printings.
        XCTAssertTrue(model.isShowingSnapshot)
        XCTAssertFalse(model.hasLoadedFreshCatalog)
        XCTAssertEqual(model.visibleSpecies.map(\.dexID), [1])
        XCTAssertEqual(model.visibleSpecies.first?.printingsCount, 2)
        XCTAssertEqual(model.visibleSpecies.first?.ownedCopies, 3)
        XCTAssertEqual(model.visibleSpecies.first?.isSummaryOnly, true)

        await model.load()

        XCTAssertFalse(model.isShowingSnapshot)
        XCTAssertTrue(model.hasLoadedFreshCatalog)
        XCTAssertNil(model.errorMessage)
        let fresh = try XCTUnwrap(model.species(dexID: 1))
        XCTAssertFalse(fresh.isSummaryOnly)
        XCTAssertEqual(fresh.printings.count, 1)
        XCTAssertEqual(fresh.ownedCopies, 5)

        // Re-saved for the next launch with the fresh counts.
        let resaved = try XCTUnwrap(store.load(language: .english))
        XCTAssertEqual(resaved.species.first?.printingsCount, 1)
        XCTAssertEqual(resaved.species.first?.ownedCopies, 5)
    }

    func testViewModelIgnoresStaleLanguageSnapshot() throws {
        let (store, directory) = makeStore()
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.save(PokedexSnapshot(catalog: makeCatalog(), language: .english))

        let model = PokedexViewModel(
            cardRepository: CardStub(stored: []),
            preferredLanguage: .appDefault,
            snapshotStore: store
        )
        XCTAssertNil(model.catalog)
        XCTAssertFalse(model.isShowingSnapshot)
        XCTAssertTrue(model.visibleSpecies.isEmpty)
    }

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

        XCTAssertTrue(model.isShowingSnapshot)
        XCTAssertTrue(model.refreshFailed)
        XCTAssertFalse(model.hasLoadedFreshCatalog)
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.visibleSpecies.map(\.dexID), [1])
    }
}
