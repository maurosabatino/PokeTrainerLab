import XCTest
@testable import PokeTrainerLab

final class ResolveExpansionMetadataUseCaseTests: XCTestCase {
    func test_execute_returnsCachedMetadataWhenAvailable() async throws {
        let set = makeSet(hash: "hash")
        let cachedMetadata = ExpansionComputedMetadata(
            setID: set.id,
            setHash: set.hash,
            regularSlotsCount: 10,
            masterVariantsCount: 20,
            releaseDate: nil,
            computedAt: Date(timeIntervalSince1970: 100)
        )

        let cacheStore = InMemoryExpansionMetadataCacheStore()
        try await cacheStore.save(cachedMetadata, for: set)

        let sut = ResolveExpansionMetadataUseCase(
            cacheStore: cacheStore
        )

        let metadata = try await sut.execute(
            set: set,
            cards: []
        )

        XCTAssertEqual(metadata, cachedMetadata)
    }

    func test_execute_buildsAndCachesMetadataWhenCacheIsMissing() async throws {
        let set = makeSet(hash: "hash")
        let card = TestPokemonCardFactory.make(
            id: "me3_1",
            name: "Spinarak",
            cardType: .pokemon,
            setCode: "me3",
            collectorNumber: "1",
            functionalCardID: "functional_spinarak",
            deckLimitID: "decklimit_spinarak"
        )

        let cacheStore = InMemoryExpansionMetadataCacheStore()

        let sut = ResolveExpansionMetadataUseCase(
            cacheStore: cacheStore
        )

        let metadata = try await sut.execute(
            set: set,
            cards: [card]
        )

        XCTAssertEqual(metadata.setID, set.id)
        XCTAssertEqual(metadata.setHash, set.hash)
        XCTAssertEqual(metadata.regularSlotsCount, 1)
        XCTAssertEqual(metadata.masterVariantsCount, 1)

        let cachedMetadata = try await cacheStore.metadata(for: set)
        XCTAssertEqual(cachedMetadata, metadata)
    }

    private func makeSet(hash: String) -> CardSet {
        CardSet(
            id: "me3_it-IT",
            code: "me3",
            name: "Megaevoluzione - Equilibrio Perfetto",
            abbreviation: "POR",
            language: CardLanguage(identifier: "it-IT"),
            recordsCount: 203,
            resourcePath: "v0.1.9.12/me3.it-IT.json",
            hash: hash,
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )
    }
}

private actor InMemoryExpansionMetadataCacheStore: ExpansionMetadataCacheStore {
    private var storage: [String: ExpansionComputedMetadata] = [:]

    func metadata(for set: CardSet) async throws -> ExpansionComputedMetadata? {
        guard let metadata = storage[set.id],
              metadata.setHash == set.hash
        else {
            return nil
        }

        return metadata
    }

    func save(_ metadata: ExpansionComputedMetadata, for set: CardSet) async throws {
        storage[set.id] = metadata
    }
}
