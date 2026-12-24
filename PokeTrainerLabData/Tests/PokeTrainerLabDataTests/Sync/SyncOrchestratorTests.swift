import Foundation
import GRDB
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

// Mock data source for sync tests. Records every call so tests verify ordering
// + counts without hitting the network.
private actor MockDataSource: CardDataSource, CardPricingDataSource {
    nonisolated let providerID: CardSourceProvider

    private var seriesByLanguage: [CardLanguage: [Series]]
    private var setsByLanguage: [CardLanguage: [CardSet]]
    private var cardsBySetAndLanguage: [String: [CardLanguage: [PokemonCard]]]
    private var pricingBySetAndLanguage: [String: [CardLanguage: [CardPricing]]]
    private let pricingFails: Bool

    private(set) var seriesCalls: [CardLanguage] = []
    private(set) var setsCalls: [CardLanguage] = []
    private(set) var cardsCalls: [(setCode: String, language: CardLanguage)] = []
    private(set) var pricingCalls: [(setCode: String, language: CardLanguage)] = []

    init(
        providerID: CardSourceProvider = .tcgDex,
        seriesByLanguage: [CardLanguage: [Series]] = [:],
        setsByLanguage: [CardLanguage: [CardSet]] = [:],
        cardsBySetAndLanguage: [String: [CardLanguage: [PokemonCard]]] = [:],
        pricingBySetAndLanguage: [String: [CardLanguage: [CardPricing]]] = [:],
        pricingFails: Bool = false
    ) {
        self.providerID = providerID
        self.seriesByLanguage = seriesByLanguage
        self.setsByLanguage = setsByLanguage
        self.cardsBySetAndLanguage = cardsBySetAndLanguage
        self.pricingBySetAndLanguage = pricingBySetAndLanguage
        self.pricingFails = pricingFails
    }

    func fetchSeries(language: CardLanguage) async throws -> SyncFetchOutcome<[Series]> {
        seriesCalls.append(language)
        let series = seriesByLanguage[language] ?? []
        return SyncFetchOutcome(
            value: series,
            coverage: [.complete(scope: .series, language: language, count: series.count)]
        )
    }

    func fetchSets(language: CardLanguage) async throws -> SyncFetchOutcome<[CardSet]> {
        setsCalls.append(language)
        let sets = setsByLanguage[language] ?? []
        return SyncFetchOutcome(
            value: sets,
            coverage: [.complete(scope: .sets, language: language, count: sets.count)]
        )
    }

    func fetchCards(setCode: String, language: CardLanguage) async throws -> SyncFetchOutcome<[PokemonCard]> {
        cardsCalls.append((setCode, language))
        let cards = cardsBySetAndLanguage[setCode]?[language] ?? []
        return SyncFetchOutcome(
            value: cards,
            coverage: [.complete(scope: .cards, language: language, setCode: setCode, count: cards.count)]
        )
    }

    func fetchPricing(setCode: String, language: CardLanguage) async throws -> [CardPricing] {
        pricingCalls.append((setCode, language))
        if pricingFails {
            throw CardDataSourceError.transport(message: "pricing boom")
        }
        return pricingBySetAndLanguage[setCode]?[language] ?? []
    }
}

@Suite(.serialized)
final class SyncOrchestratorTests {
    private let english = CardLanguage.english
    private let italian = CardLanguage(identifier: "it-IT")

    private func makeCard(
        baseID: String, name: String, setCode: String, language: CardLanguage
    ) -> PokemonCard {
        let canonical = TCGDexMapper.normalizeCanonical(name)
        let identity = CardIdentity(
            variantID: "\(baseID)_\(language.identifier)",
            functionalCardID: "func_\(canonical)",
            deckLimitID: "decklimit_pokemon_\(canonical)",
            localizedNameKey: "loc_\(canonical)"
        )
        return PokemonCard(
            id: identity.variantID,
            identity: identity,
            name: name,
            cardType: .pokemon,
            language: language,
            setCode: setCode,
            setAbbreviation: "DRI",
            collectorNumber: CollectorNumber(full: "1", numerator: "1", denominator: "", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil)
        )
    }

    private func makeSet(_ code: String, language: CardLanguage) -> CardSet {
        CardSet(
            id: "\(code)_\(language.identifier)",
            code: code,
            name: "Test",
            abbreviation: "TST",
            language: language,
            recordsCount: 1,
            resourcePath: "",
            hash: "h",
            seriesID: "sv",
            sortOrder: 0
        )
    }

    @Test
    func test_syncCatalog_persistsForRequestedLanguages() async throws {
        let database = try AppDatabase.inMemory()
        let series = [Series(id: "sv", name: "SV", numberOfSet: 20, sortOrder: 0)]
        let englishSets = [makeSet("sv10", language: english)]
        let italianSets = [makeSet("sv10", language: italian)]
        let englishCards = [makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)]
        let italianCards = [makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: italian)]
        let mock = MockDataSource(
            seriesByLanguage: [english: series, italian: series],
            setsByLanguage: [english: englishSets, italian: italianSets],
            cardsBySetAndLanguage: ["sv10": [english: englishCards, italian: italianCards]]
        )
        let orchestrator = SyncOrchestrator(dataSource: mock, database: database)

        let result = await orchestrator.syncCatalog(languages: [english, italian])

        #expect((result.failures) == [])
        #expect((result.cardsUpserted) == 2, Comment(rawValue: "one EN card + one IT card persisted"))
        #expect((result.setsUpserted) == 2)
    }

    @Test
    func test_syncCatalog_isolatesPerLanguageFailures() async throws {
        let database = try AppDatabase.inMemory()

        actor PartialFail: CardDataSource {
            nonisolated let providerID: CardSourceProvider = .tcgDex
            func fetchSeries(language: CardLanguage) async throws -> SyncFetchOutcome<[Series]> {
                if language.identifier == "it-IT" {
                    throw CardDataSourceError.transport(message: "boom")
                }
                let series = [Series(id: "sv", name: "SV", numberOfSet: 20, sortOrder: 0)]
                return SyncFetchOutcome(
                    value: series,
                    coverage: [.complete(scope: .series, language: language, count: series.count)]
                )
            }
            func fetchSets(language: CardLanguage) async throws -> SyncFetchOutcome<[CardSet]> {
                if language.identifier == "it-IT" {
                    return SyncFetchOutcome(value: [], coverage: [.complete(scope: .sets, language: language, count: 0)])
                }
                let sets = [
                    CardSet(id: "sv10_en-US", code: "sv10", name: "X", abbreviation: "X",
                            language: language, recordsCount: 1, resourcePath: "", hash: "h",
                            seriesID: "sv", sortOrder: 0)
                ]
                return SyncFetchOutcome(
                    value: sets,
                    coverage: [.complete(scope: .sets, language: language, count: sets.count)]
                )
            }
            func fetchCards(setCode: String, language: CardLanguage) async throws -> SyncFetchOutcome<[PokemonCard]> {
                SyncFetchOutcome(
                    value: [],
                    coverage: [.complete(scope: .cards, language: language, setCode: setCode, count: 0)]
                )
            }
        }
        let orchestrator = SyncOrchestrator(dataSource: PartialFail(), database: database)
        let result = await orchestrator.syncCatalog(languages: [CardLanguage(identifier: "it-IT"), .english])
        #expect((result.failures.count) == 1)
        #expect((result.failures.first?.language.identifier) == "it-IT")
        #expect((result.setsUpserted) == 1, Comment(rawValue: "English pass should still run"))
    }

    @Test
    func test_syncCatalog_secondRunSkipsUnchangedEntities() async throws {
        let database = try AppDatabase.inMemory()
        let series = [Series(id: "sv", name: "SV", numberOfSet: 20, sortOrder: 0)]
        let englishSets = [makeSet("sv10", language: english)]
        let englishCards = [makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)]
        let mock = MockDataSource(
            seriesByLanguage: [english: series],
            setsByLanguage: [english: englishSets],
            cardsBySetAndLanguage: ["sv10": [english: englishCards]]
        )
        let orchestrator = SyncOrchestrator(dataSource: mock, database: database)

        _ = await orchestrator.syncCatalog(languages: [english])
        let second = await orchestrator.syncCatalog(languages: [english])

        #expect((second.cardsUpserted) == 0)
        #expect((second.cardsSkipped) == 1)
        #expect((second.setsUpserted) == 0)
        #expect((second.setsSkipped) == 1)
    }

    @Test
    func test_syncCards_singleSetAndLanguage() async throws {
        let database = try AppDatabase.inMemory()
        let setRepo = try #require(database.cardSetRepository as? GRDBCardSetRepository)
        try await setRepo.upsert([makeSet("sv10", language: english)])
        let cards = [makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)]
        let mock = MockDataSource(cardsBySetAndLanguage: ["sv10": [english: cards]])
        let orchestrator = SyncOrchestrator(dataSource: mock, database: database)
        let result = await orchestrator.syncCards(setCode: "sv10", language: english)
        #expect((result.cardsUpserted) == 1)
        #expect(result.failures.isEmpty)
    }

    @Test
    func test_syncCards_readsMissingPinnedArchetypeWithoutChangingOwnership() async throws {
        let database = try AppDatabase.inMemory()
        let setRepo = try #require(database.cardSetRepository as? GRDBCardSetRepository)
        try await setRepo.upsert([makeSet("30th", language: italian)])
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data("""
        {"id":"30th-001","localId":"001","name":"Exeggcute","category":"Pokemon",
         "variants":{"normal":true},"hp":50,"set":{"id":"30th","name":"30th Celebration"}}
        """.utf8))
        let cards = TCGDexMapper.mapCards(
            englishDetail: detail, localizedDetail: detail, language: italian,
            fallbackSetCode: "30th", fallbackSetAbbreviation: "30C"
        )
        let card = try #require(cards.first)
        #expect(card.identity.archetypeID == "0x8ec0aeb3")
        try await database.dbWriter.write { db in
            var stale = RecordMappers.record(from: card)
            stale.archetypeID = nil
            try stale.insert(db)
            try RecordMappers.record(from: CardOwnership(variantID: card.id, copiesCount: 2)).insert(db)
        }
        let source = MockDataSource(cardsBySetAndLanguage: ["30th": [italian: cards]])
        let orchestrator = SyncOrchestrator(dataSource: source, database: database)
        let result = await orchestrator.syncCards(setCode: "30th", language: italian)
        #expect(result.failures.isEmpty)
        // The warm read resolves the exact family before sync delta comparison.
        #expect(result.cardsUpserted == 0)
        let refreshed = try await database.cardRepository.card(id: card.id, language: italian)
        #expect(refreshed.identity == card.identity)
        let ownership = try await database.cardOwnershipRepository.ownership(for: card.id)
        #expect(ownership?.copiesCount == 2)
        let repeated = await orchestrator.syncCards(setCode: "30th", language: italian)
        #expect(repeated.failures.isEmpty)
        #expect(repeated.cardsUpserted == 0)
    }

    @Test
    func test_syncCards_persistsPricingWhenDataSourceProvidesIt() async throws {
        let database = try AppDatabase.inMemory()
        let setRepo = try #require(database.cardSetRepository as? GRDBCardSetRepository)
        try await setRepo.upsert([makeSet("sv10", language: english)])
        let card = makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)
        let pricing = CardPricing(
            variantID: card.id,
            language: english,
            sourceProvider: .tcgDex,
            refreshedAt: "2026-06-27T21:03:49.996Z",
            entries: [
                CardPriceEntry(
                    market: .tcgPlayer,
                    currencyCode: "USD",
                    productID: "487828",
                    variant: "normal",
                    marketPrice: 0.08
                )
            ]
        )
        let mock = MockDataSource(
            cardsBySetAndLanguage: ["sv10": [english: [card]]],
            pricingBySetAndLanguage: ["sv10": [english: [pricing]]]
        )
        let orchestrator = SyncOrchestrator(dataSource: mock, database: database)

        let result = await orchestrator.syncCards(setCode: "sv10", language: english)

        #expect((result.cardsUpserted) == 1)
        #expect(result.failures.isEmpty)
        let storedPricing = try await database.cardPricingRepository.pricing(for: card.id)
        #expect(storedPricing == pricing)
        let pricingCalls = await mock.pricingCalls
        #expect((pricingCalls.count) == 1)
        #expect((pricingCalls.first?.setCode) == "sv10")
        #expect((pricingCalls.first?.language) == english)
    }

    @Test
    func test_syncCards_partialDetailFailures_areAggregatedAndSetIsNotComplete() async throws {
        let database = try AppDatabase.inMemory()
        let setRepo = try #require(database.cardSetRepository as? GRDBCardSetRepository)
        try await setRepo.upsert([makeSet("sv10", language: english)])
        let obtained = makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)
        let logger = CapturingLogger()
        let orchestrator = SyncOrchestrator(
            dataSource: PartialDetailDataSource(cards: [obtained], expectedCount: 2),
            database: database,
            logger: logger
        )

        let result = await orchestrator.syncCards(setCode: "sv10", language: english)

        #expect((result.cardsUpserted) == 1, Comment(rawValue: "obtained cards are still persisted"))
        #expect(result.isPartial)
        #expect(!(result.isComplete), Comment(rawValue: "a set below the completeness threshold is not complete"))
        #expect(result.hasFailures, Comment(rawValue: "existing hasFailures callers must not checkpoint this set"))
        #expect((result.failures.count) == 1)
        #expect((result.failures.first?.stage) == .cards)
        #expect((result.failures.first?.setCode) == "sv10")
        let cardsCoverage = try #require(result.coverage.first { $0.scope == .cards })
        #expect((cardsCoverage.expectedCount) == 2)
        #expect((cardsCoverage.obtainedCount) == 1)
        #expect((cardsCoverage.language) == english)
        #expect((result.detailFailures.map(\.itemID)) == ["sv10-2"])
        #expect(logger.warnings.contains { $0.contains("Partial sync") && $0.contains("sv10") })
        let persisted = try await database.cardRepository.cards()
        #expect((persisted.map(\.id)) == [obtained.id])
    }

    @Test
    func test_syncCards_partialAboveCustomThreshold_isPartialButComplete() async throws {
        let database = try AppDatabase.inMemory()
        let obtained = makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)
        let orchestrator = SyncOrchestrator(
            dataSource: PartialDetailDataSource(cards: [obtained], expectedCount: 2),
            database: database,
            completenessThreshold: 0.5
        )

        let result = await orchestrator.syncCards(setCode: "sv10", language: english)

        #expect(result.isPartial, Comment(rawValue: "the gap stays visible above the threshold"))
        #expect(result.isComplete)
        #expect(result.failures.isEmpty)
        #expect((result.detailFailures.map(\.itemID)) == ["sv10-2"])
    }

    @Test
    func test_syncCards_pricingFailure_isBestEffortPartialAndLogged() async throws {
        let database = try AppDatabase.inMemory()
        let card = makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)
        let mock = MockDataSource(
            cardsBySetAndLanguage: ["sv10": [english: [card]]],
            pricingFails: true
        )
        let logger = CapturingLogger()
        let orchestrator = SyncOrchestrator(dataSource: mock, database: database, logger: logger)

        let result = await orchestrator.syncCards(setCode: "sv10", language: english)

        #expect((result.cardsUpserted) == 1)
        #expect(result.isPartial)
        #expect(result.isComplete, Comment(rawValue: "pricing must not block card completeness"))
        #expect(result.failures.isEmpty)
        let pricingCoverage = try #require(result.coverage.first { $0.scope == .pricing })
        #expect(pricingCoverage.isPartial)
        #expect((pricingCoverage.requirement) == .bestEffort)
        #expect(logger.warnings.contains { $0.contains("Pricing sync failed") })
    }
}

/// Fake whose card details partially fail: returns the obtained cards with
/// explicit coverage for the missing detail, like `TCGDexCardDataSource`.
private actor PartialDetailDataSource: CardDataSource {
    nonisolated let providerID: CardSourceProvider = .tcgDex
    private let cards: [PokemonCard]
    private let expectedCount: Int

    init(cards: [PokemonCard], expectedCount: Int) {
        self.cards = cards
        self.expectedCount = expectedCount
    }

    func fetchSeries(language: CardLanguage) async throws -> SyncFetchOutcome<[Series]> {
        SyncFetchOutcome(value: [], coverage: [.complete(scope: .series, language: language, count: 0)])
    }

    func fetchSets(language: CardLanguage) async throws -> SyncFetchOutcome<[CardSet]> {
        SyncFetchOutcome(value: [], coverage: [.complete(scope: .sets, language: language, count: 0)])
    }

    func fetchCards(setCode: String, language: CardLanguage) async throws -> SyncFetchOutcome<[PokemonCard]> {
        SyncFetchOutcome(
            value: cards,
            coverage: [SyncCoverage(
                scope: .cards, language: language, setCode: setCode,
                expectedCount: expectedCount, obtainedCount: cards.count,
                failures: [SyncDetailFailure(
                    scope: .cards, language: language, setCode: setCode, itemID: "sv10-2",
                    kind: .transport, message: "detail boom"
                )]
            )]
        )
    }
}

private final class CapturingLogger: AppLogger, @unchecked Sendable {
    private let lock = NSLock()
    private var warningStorage: [String] = []
    var warnings: [String] {
        lock.lock()
        defer { lock.unlock() }
        return warningStorage
    }

    func debug(_ message: String) {}
    func info(_ message: String) {}
    func warning(_ message: String) {
        lock.lock()
        warningStorage.append(message)
        lock.unlock()
    }
    func error(_ message: String) {}
}
