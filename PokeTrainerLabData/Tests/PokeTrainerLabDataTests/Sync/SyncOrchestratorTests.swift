import XCTest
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

    private(set) var seriesCalls: [CardLanguage] = []
    private(set) var setsCalls: [CardLanguage] = []
    private(set) var cardsCalls: [(setCode: String, language: CardLanguage)] = []
    private(set) var pricingCalls: [(setCode: String, language: CardLanguage)] = []

    init(
        providerID: CardSourceProvider = .tcgDex,
        seriesByLanguage: [CardLanguage: [Series]] = [:],
        setsByLanguage: [CardLanguage: [CardSet]] = [:],
        cardsBySetAndLanguage: [String: [CardLanguage: [PokemonCard]]] = [:],
        pricingBySetAndLanguage: [String: [CardLanguage: [CardPricing]]] = [:]
    ) {
        self.providerID = providerID
        self.seriesByLanguage = seriesByLanguage
        self.setsByLanguage = setsByLanguage
        self.cardsBySetAndLanguage = cardsBySetAndLanguage
        self.pricingBySetAndLanguage = pricingBySetAndLanguage
    }

    func fetchSeries(language: CardLanguage) async throws -> [Series] {
        seriesCalls.append(language)
        return seriesByLanguage[language] ?? []
    }

    func fetchSets(language: CardLanguage) async throws -> [CardSet] {
        setsCalls.append(language)
        return setsByLanguage[language] ?? []
    }

    func fetchCards(setCode: String, language: CardLanguage) async throws -> [PokemonCard] {
        cardsCalls.append((setCode, language))
        return cardsBySetAndLanguage[setCode]?[language] ?? []
    }

    func fetchPricing(setCode: String, language: CardLanguage) async throws -> [CardPricing] {
        pricingCalls.append((setCode, language))
        return pricingBySetAndLanguage[setCode]?[language] ?? []
    }
}

final class SyncOrchestratorTests: XCTestCase {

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

        XCTAssertEqual(result.failures, [])
        XCTAssertEqual(result.cardsUpserted, 2, "one EN card + one IT card persisted")
        XCTAssertEqual(result.setsUpserted, 2)
    }

    func test_syncCatalog_isolatesPerLanguageFailures() async throws {
        let database = try AppDatabase.inMemory()

        actor PartialFail: CardDataSource {
            nonisolated let providerID: CardSourceProvider = .tcgDex
            func fetchSeries(language: CardLanguage) async throws -> [Series] {
                if language.identifier == "it-IT" {
                    throw CardDataSourceError.transport(message: "boom")
                }
                return [Series(id: "sv", name: "SV", numberOfSet: 20, sortOrder: 0)]
            }
            func fetchSets(language: CardLanguage) async throws -> [CardSet] {
                if language.identifier == "it-IT" { return [] }
                return [
                    CardSet(id: "sv10_en-US", code: "sv10", name: "X", abbreviation: "X",
                            language: language, recordsCount: 1, resourcePath: "", hash: "h",
                            seriesID: "sv", sortOrder: 0)
                ]
            }
            func fetchCards(setCode: String, language: CardLanguage) async throws -> [PokemonCard] { [] }
        }
        let orchestrator = SyncOrchestrator(dataSource: PartialFail(), database: database)
        let result = await orchestrator.syncCatalog(languages: [CardLanguage(identifier: "it-IT"), .english])
        XCTAssertEqual(result.failures.count, 1)
        XCTAssertEqual(result.failures.first?.language.identifier, "it-IT")
        XCTAssertEqual(result.setsUpserted, 1, "English pass should still run")
    }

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

        XCTAssertEqual(second.cardsUpserted, 0)
        XCTAssertEqual(second.cardsSkipped, 1)
        XCTAssertEqual(second.setsUpserted, 0)
        XCTAssertEqual(second.setsSkipped, 1)
    }

    func test_syncCards_singleSetAndLanguage() async throws {
        let database = try AppDatabase.inMemory()
        let setRepo = try XCTUnwrap(database.cardSetRepository as? GRDBCardSetRepository)
        try await setRepo.upsert([makeSet("sv10", language: english)])
        let cards = [makeCard(baseID: "sv10-1", name: "Bulbasaur", setCode: "sv10", language: english)]
        let mock = MockDataSource(cardsBySetAndLanguage: ["sv10": [english: cards]])
        let orchestrator = SyncOrchestrator(dataSource: mock, database: database)
        let result = await orchestrator.syncCards(setCode: "sv10", language: english)
        XCTAssertEqual(result.cardsUpserted, 1)
        XCTAssertTrue(result.failures.isEmpty)
    }

    func test_syncCards_persistsPricingWhenDataSourceProvidesIt() async throws {
        let database = try AppDatabase.inMemory()
        let setRepo = try XCTUnwrap(database.cardSetRepository as? GRDBCardSetRepository)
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

        XCTAssertEqual(result.cardsUpserted, 1)
        XCTAssertTrue(result.failures.isEmpty)
        let storedPricing = try await database.cardPricingRepository.pricing(for: card.id)
        XCTAssertEqual(storedPricing, pricing)
        let pricingCalls = await mock.pricingCalls
        XCTAssertEqual(pricingCalls.count, 1)
        XCTAssertEqual(pricingCalls.first?.setCode, "sv10")
        XCTAssertEqual(pricingCalls.first?.language, english)
    }
}
