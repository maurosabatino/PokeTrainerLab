import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class TCGDexCardPricingProviderTests {
    @Test
    func test_refreshFetchesOnlyEnglishCardAndPersistsLocalizedSnapshot() async throws {
        let database = try AppDatabase.inMemory()
        let client = try PricingHTTPStub(data: FixtureLoader.data("tcgdex_card_sv01-001_en"))
        let provider = TCGDexCardPricingProvider(repository: database.cardPricingRepository, httpClient: client)
        let italian = CardLanguage(identifier: "it-IT")
        let snapshot = try await provider.refreshPricing(cardID: "sv01-001", language: italian)
        let cached = try await provider.cachedPricing(cardID: "sv01-001", language: italian)
        #expect(snapshot == cached)
        #expect((snapshot?.variantID) == "sv01-001_it-IT")
        let requests = await client.requests
        #expect((requests.map(\.path)) == ["/v2/en/cards/sv01-001"])
        let standard = try #require(snapshot?.entries.first { $0.market == .cardmarket && $0.variant == nil })
        #expect((standard.average1) == 0.06)
        #expect((standard.average7) == 0.04)
        #expect((standard.average30) == 3.48)
    }

    @Test
    func test_cachedBatchMapsLocalizedSnapshotsToWatchedVariantsWithoutNetwork() async throws {
        let database = try AppDatabase.inMemory()
        let client = PricingHTTPStub(data: Data())
        let provider = TCGDexCardPricingProvider(repository: database.cardPricingRepository, httpClient: client)
        let italian = CardLanguage(identifier: "it-IT")
        let price = CardPricing(variantID: "sv01-001_it-IT", language: italian, sourceProvider: .tcgDex, entries: [])
        try await database.cardPricingRepository.save([price])
        let watch = PriceWatchItem(
            variantID: "sv01-001_it-IT__reverse", cardName: "Watched", setCode: "sv01",
            collectorNumber: "001", language: italian, hasStoredPricingSource: true, thresholdEUR: 10
        )
        let otherLanguage = PriceWatchItem(
            variantID: "sv01-001_en-US", cardName: "Watched", setCode: "sv01",
            collectorNumber: "001", language: .english, hasStoredPricingSource: true, thresholdEUR: 10
        )
        let result = try await provider.cachedPricing(for: [watch, otherLanguage])
        let requests = await client.requests
        #expect(result == [watch.variantID: price])
        #expect(requests.isEmpty)
    }

    @Test
    func test_failedRefreshPreservesCachedPrices() async throws {
        let database = try AppDatabase.inMemory()
        let old = CardPricing(
            variantID: "sv01-001_en-US", language: .english, sourceProvider: .tcgDex,
            entries: [CardPriceEntry(market: .cardmarket, currencyCode: "EUR", low: 0.02)]
        )
        try await database.cardPricingRepository.save([old])
        let provider = TCGDexCardPricingProvider(
            repository: database.cardPricingRepository, httpClient: PricingHTTPStub(data: Data())
        )
        do {
            _ = try await provider.refreshPricing(cardID: "sv01-001", language: .english)
            Issue.record(Comment(rawValue: "Malformed data must throw"))
        } catch {
            let cached = try await provider.cachedPricing(cardID: "sv01-001", language: .english)
            #expect(cached == old)
        }
    }

    @Test
    func test_absentPricingIsNotConvertedToZero() async throws {
        let database = try AppDatabase.inMemory()
        let provider = TCGDexCardPricingProvider(
            repository: database.cardPricingRepository,
            httpClient: PricingHTTPStub(data: Data(#"{"id":"base1-4"}"#.utf8))
        )
        let snapshot = try await provider.refreshPricing(cardID: "base1-4", language: .english)
        #expect(snapshot == nil)
    }

    @Test
    func test_legacySnapshotWithoutRollingAveragesRemainsDecodable() throws {
        let json = #"{"market":"cardmarket","currencyCode":"EUR","low":0.02}"#
        let entry = try JSONDecoder().decode(CardPriceEntry.self, from: Data(json.utf8))
        #expect((entry.low) == 0.02)
        #expect((entry.average7) == nil)
    }
}

private actor PricingHTTPStub: HTTPDataClient {
    let data: Data
    private(set) var requests: [URL] = []

    init(data: Data) {
        self.data = data
    }

    func data(from url: URL) async throws -> Data {
        requests.append(url)
        return data
    }
}
