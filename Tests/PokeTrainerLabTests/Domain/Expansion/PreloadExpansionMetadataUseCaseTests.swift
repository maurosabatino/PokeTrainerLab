import XCTest
@testable import PokeTrainerLab

final class PreloadExpansionMetadataUseCaseTests: XCTestCase {
    func test_execute_preloadsMetadataForAllSets() async throws {
        let firstSet = makeSet(
            id: "me3_it-IT",
            code: "me3",
            hash: "hash-me3"
        )

        let secondSet = makeSet(
            id: "sv8_it-IT",
            code: "sv8",
            hash: "hash-sv8"
        )

        let repository = StubCardRepository(
            cardsBySetID: [
                firstSet.id: [
                    makeCard(
                        id: "me3_1",
                        setCode: "me3",
                        collectorNumber: "1"
                    )
                ],
                secondSet.id: [
                    makeCard(
                        id: "sv8_1",
                        setCode: "sv8",
                        collectorNumber: "1"
                    ),
                    makeCard(
                        id: "sv8_1_ph",
                        setCode: "sv8",
                        collectorNumber: "1",
                        foil: CardFoil(
                            type: "FLAT_SILVER",
                            mask: "REVERSE"
                        )
                    )
                ]
            ]
        )

        let cacheStore = InMemoryExpansionMetadataCacheStore()

        let sut = PreloadExpansionMetadataUseCase(
            cardRepository: repository,
            resolveExpansionMetadataUseCase: ResolveExpansionMetadataUseCase(
                cacheStore: cacheStore
            )
        )

        let result = await sut.execute(
            sets: [
                firstSet,
                secondSet
            ]
        )

        XCTAssertEqual(result.failures, [])
        XCTAssertEqual(result.metadata.count, 2)

        // Sets resolve concurrently, so completion order is not deterministic.
        let firstMetadata = result.metadata.first { $0.setID == firstSet.id }
        XCTAssertEqual(firstMetadata?.regularSlotsCount, 1)
        XCTAssertEqual(firstMetadata?.masterVariantsCount, 1)

        let secondMetadata = result.metadata.first { $0.setID == secondSet.id }
        XCTAssertEqual(secondMetadata?.regularSlotsCount, 1)
        XCTAssertEqual(secondMetadata?.masterVariantsCount, 2)

        let firstCached = try await cacheStore.metadata(for: firstSet)
        XCTAssertNotNil(firstCached)
        let secondCached = try await cacheStore.metadata(for: secondSet)
        XCTAssertNotNil(secondCached)
    }

    func test_execute_keepsGoingWhenASetFails() async {
        let validSet = makeSet(
            id: "me3_it-IT",
            code: "me3",
            hash: "hash-me3"
        )

        let failingSet = makeSet(
            id: "broken_it-IT",
            code: "broken",
            hash: "hash-broken"
        )

        let repository = StubCardRepository(
            cardsBySetID: [
                validSet.id: [
                    makeCard(
                        id: "me3_1",
                        setCode: "me3",
                        collectorNumber: "1"
                    )
                ]
            ],
            failingSetIDs: [
                failingSet.id
            ]
        )

        let sut = PreloadExpansionMetadataUseCase(
            cardRepository: repository,
            resolveExpansionMetadataUseCase: ResolveExpansionMetadataUseCase()
        )

        let result = await sut.execute(
            sets: [
                validSet,
                failingSet
            ]
        )

        XCTAssertEqual(result.metadata.count, 1)
        XCTAssertEqual(result.metadata.first?.setID, validSet.id)
        XCTAssertEqual(result.failures.count, 1)
        XCTAssertEqual(result.failures.first?.setID, failingSet.id)
        XCTAssertEqual(result.failures.first?.setCode, "broken")
    }

    private func makeSet(
        id: String,
        code: String,
        hash: String
    ) -> CardSet {
        CardSet(
            id: id,
            code: code,
            name: code,
            abbreviation: code.uppercased(),
            language: CardLanguage(identifier: "it-IT"),
            recordsCount: 1,
            resourcePath: "v0.1.9.12/\(code).it-IT.json",
            hash: hash,
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )
    }

    private func makeCard(
        id: String,
        setCode: String,
        collectorNumber: String,
        foil: CardFoil? = nil
    ) -> PokemonCard {
        TestPokemonCardFactory.make(
            id: id,
            name: "Card \(id)",
            cardType: .pokemon,
            setCode: setCode,
            collectorNumber: collectorNumber,
            functionalCardID: "functional_\(setCode)_\(collectorNumber)",
            deckLimitID: "decklimit_\(setCode)_\(collectorNumber)",
            foil: foil
        )
    }
}

private final class StubCardRepository: CardRepository {
    private let cardsBySetID: [CardSet.ID: [PokemonCard]]
    private let failingSetIDs: Set<CardSet.ID>

    init(
        cardsBySetID: [CardSet.ID: [PokemonCard]],
        failingSetIDs: Set<CardSet.ID> = []
    ) {
        self.cardsBySetID = cardsBySetID
        self.failingSetIDs = failingSetIDs
    }

    func cards() async throws -> [PokemonCard] {
        cardsBySetID.values.flatMap { $0 }
    }

    func cards(set: CardSet) async throws -> [PokemonCard] {
        if failingSetIDs.contains(set.id) {
            throw StubCardRepositoryError.failedSet(set.id)
        }

        return cardsBySetID[set.id] ?? []
    }

    func card(id: PokemonCard.ID) async throws -> PokemonCard {
        guard let card = cardsBySetID.values.flatMap({ $0 }).first(where: { $0.id == id }) else {
            throw StubCardRepositoryError.cardNotFound(id)
        }

        return card
    }

    func cards(matchingDeckLimitID deckLimitID: String, language _: CardLanguage) async throws -> [PokemonCard] {
        cardsBySetID.values.flatMap { cards in cards }.filter { $0.identity.deckLimitID == deckLimitID }
    }

    func cards(matchingName name: String, language _: CardLanguage) async throws -> [PokemonCard] {
        cardsBySetID.values.flatMap { cards in cards }.filter { $0.name == name }
    }

    func cards(setAbbreviation: String, collectorNumber: String, language _: CardLanguage) async throws -> [PokemonCard] {
        []
    }
}

private enum StubCardRepositoryError: Error, Equatable {
    case failedSet(CardSet.ID)
    case cardNotFound(PokemonCard.ID)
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
