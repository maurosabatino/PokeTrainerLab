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

    private func reference(_ number: String, name: String, suffix: String = "", language: CardLanguage = .italian) -> CardTraderCardReference {
        CardTraderCardReference(variantID: "me05-\(number)_\(language.identifier)" + suffix, name: name,
            setCode: "me05", setAbbreviation: "PBL", setName: "Buio Pesto", collectorNumber: number,
            language: language, sourceProvider: .tcgDex)
    }

    @Test
    func testLocalizedPBLPrintingEvidenceUsesExactCanonicalIDsAndReusesAlreadyFetchedDetail() async throws {
        // Minimal recorded fields of the current TCGdex EN responses.
        let rows = [("107", "Scambio di Energia", "Energy Switch", 895892, 704864),
                    ("113", "Bomba Assurda", "Tremendous Bomb", 895898, 704870)]
        for (number, italian, english, cmID, tcgID) in rows {
            let database = try AppDatabase.inMemory()
            let json = """
            {"id":"me05-\(number)","localId":"\(number)","name":"\(english)","category":"Trainer",
             "set":{"id":"me05","name":"Pitch Black"},"variants":{"holo":true,"normal":false,"reverse":false},
             "variants_detailed":[{"type":"holo","size":"standard","thirdParty":{"cardmarket":\(cmID),"tcgplayer":\(tcgID)}}]}
            """
            let client = PricingHTTPStub(data: Data(json.utf8))
            let provider = TCGDexCardPricingProvider(repository: database.cardPricingRepository, httpClient: client)
            _ = try await provider.refreshPricing(cardID: "me05-\(number)", language: .italian)
            let reference = reference(number, name: italian)
            let expected = try #require(await provider.cardTraderEvidence(for: reference))
            #expect(expected.matches(reference))
            #expect(expected.canonicalName == english)
            #expect(expected.canonicalSetName == "Pitch Black")
            #expect(expected.cardmarketID == cmID)
            #expect(expected.tcgPlayerID == tcgID)
            #expect(expected.blueprintID == nil)
            #expect(expected.permitsNameNumberAutomatic)
            #expect(try await provider.cardTraderEvidence(for: reference) == expected)
            let requests = await client.requests
            #expect(requests.map(\.path) == ["/v2/en/cards/me05-\(number)"])
        }
    }

    @Test
    func testDifferentFinishesDoNotShareEvidenceAndMissingSiblingDoesNotBorrowBaseIDs() async throws {
        let database = try AppDatabase.inMemory()
        let json = #"{"id":"me05-107","localId":"107","name":"Energy Switch","set":{"id":"me05","name":"Pitch Black"},"variants_detailed":[{"type":"normal","thirdParty":{"cardmarket":111,"tcgplayer":222,"cardtrader":333}},{"type":"reverse","thirdParty":{"cardmarket":111,"tcgplayer":444,"cardtrader":333}}]}"#
        let provider = TCGDexCardPricingProvider(repository: database.cardPricingRepository, httpClient: PricingHTTPStub(data: Data(json.utf8)))
        let base = try #require(await provider.cardTraderEvidence(for: reference("107", name: "Scambio di Energia")))
        #expect(base.cardmarketID == nil) // shared CM product, does not prove a finish
        #expect(base.blueprintID == nil)
        #expect(base.tcgPlayerID == 222)
        #expect(!base.permitsNameNumberAutomatic)
        let reverse = try #require(await provider.cardTraderEvidence(for: reference("107", name: "Scambio di Energia", suffix: "__reverse")))
        #expect(reverse.cardmarketID == nil)
        #expect(reverse.blueprintID == nil)
        #expect(reverse.tcgPlayerID == 444)
        let unknown = try #require(await provider.cardTraderEvidence(for: reference("107", name: "Scambio di Energia", suffix: "__reverse+stamp-league")))
        #expect(unknown.cardmarketID == nil && unknown.tcgPlayerID == nil && unknown.blueprintID == nil)
        #expect(!unknown.permitsNameNumberAutomatic)
    }

    @Test
    func testCachedExactBlueprintNeedsNoNetworkAndNeverReadsAnotherLanguage() async throws {
        let database = try AppDatabase.inMemory()
        let ref = reference("107", name: "Scambio di Energia")
        try await database.cardPricingRepository.save([CardPricing(variantID: ref.variantID, language: .italian,
            sourceProvider: .tcgDex, entries: [], cardTraderBlueprintIDsByPrinting: [ref.variantID: 399453])])
        let client = PricingHTTPStub(data: Data())
        let provider = TCGDexCardPricingProvider(repository: database.cardPricingRepository, httpClient: client)
        #expect(try await provider.cardTraderEvidence(for: ref)?.blueprintID == 399453)
        #expect(try await provider.cardTraderEvidence(for: reference("107", name: "Energy Switch", language: .english)) == nil)
        let calls = await client.requests
        #expect(calls.map(\.path) == ["/v2/en/cards/me05-107"])
    }

    @Test
    func testCanonicalWrongSetOrNumberIsNotEvidenceAndJapaneseNeverCrossesToEnglishCatalog() async throws {
        let database = try AppDatabase.inMemory()
        let wrong = #"{"id":"me05-107","localId":"108","name":"Another Card","set":{"id":"me06","name":"Delta Reign"},"variants_detailed":[{"type":"holo","thirdParty":{"cardmarket":123}}]}"#
        let client = PricingHTTPStub(data: Data(wrong.utf8))
        let provider = TCGDexCardPricingProvider(repository: database.cardPricingRepository, httpClient: client)
        #expect(try await provider.cardTraderEvidence(for: reference("107", name: "Scambio di Energia")) == nil)
        #expect(try await provider.cardTraderEvidence(for: reference("107", name: "日本語", language: .japanese)) == nil)
        let requests = await client.requests
        #expect(requests.map(\.path) == ["/v2/en/cards/me05-107", "/v2/ja/cards/me05-107"])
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
