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

    // Minimal recorded identities/buckets from the public TCGdex sv08-050
    // response on 2026-12-24. The price guide confirms the two numeric
    // products, not their stamps. Do not invent a corrected assignment.
    private let conflictingPrintings = """
        {"id":"sv08-050","localId":"050","name":"Quaxly","category":"Pokemon",
         "set":{"id":"sv08","name":"Surging Sparks"},"variants":{"normal":true,"reverse":true},
         "variants_detailed":[
          {"type":"normal","thirdParty":{"cardmarket":794947,"tcgplayer":590031},
           "pricing":{"cardmarket":{"idProduct":794947,"low":59.9,"trend":14.34,"avg1":0.05,"trend-holo":0}}},
          {"type":"reverse","thirdParty":{"cardmarket":794947,"tcgplayer":590031},
           "pricing":{"cardmarket":{"idProduct":794947,"low":59.9,"trend":14.34,"avg1":0.05,"trend-holo":0}}},
          {"type":"normal","stamp":["horizons"],"thirdParty":{"cardmarket":794316},
           "pricing":{"cardmarket":{"idProduct":794316,"low":0.02,"trend":0.02,"avg1":0.02,"low-holo":0.02}}}],
         "pricing":{"cardmarket":{"idProduct":794947,"low":59.9,"trend":14.34,"avg1":0.05,"trend-holo":0},
                    "tcgplayer":{"unit":"USD","normal":{"productId":590031,"lowPrice":0.01}}}}
        """

    @Test
    func mixedPromoContradictionQuarantinesSourceIDsEvenWithoutPriceDisparity() throws {
        // Structural mismatch alone must be sufficient on fresh detail;
        // zero reverse price on the ordinary product, positive reverse on
        // a product described exclusively as a named normal stamp.
        let adjusted = conflictingPrintings.replacingOccurrences(of: "59.9", with: "0.02")
            .replacingOccurrences(of: "14.34", with: "0.02")
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(adjusted.utf8))
        #expect(TCGDexMapper.cardmarketIdentityUnverified(detail))
        let price = try #require(TCGDexMapper.mapPricing(englishDetail: detail, language: .italian))
        #expect(price.cardmarketProductIDsByPrinting == [:])
        #expect(price.entries.count == 1)
        #expect(price.entries[0].market == .tcgPlayer)
    }

    @Test
    func warmCacheAndRefreshFailClosedForMixedStampedPrintings() async throws {
        let database = try AppDatabase.inMemory()
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(conflictingPrintings.utf8))
        let cards = TCGDexMapper.mapCards(englishDetail: detail, localizedDetail: detail,
            language: .italian, fallbackSetCode: "sv08", fallbackSetAbbreviation: "SSP")
        #expect(cards.count == 3)
        try await GRDBCardRepository(database: database).upsert(cards)
        let base = "sv08-050_it-IT"
        let old = CardPricing(variantID: base, language: .italian, sourceProvider: .tcgDex, entries: [
            .init(market: .cardmarket, currencyCode: "EUR", productID: "794947", low: 59.9, trend: 14.34, average1: 0.05),
            .init(market: .tcgPlayer, currencyCode: "USD", variant: "normal", low: 0.01)
        ], cardTraderBlueprintIDsByPrinting: [base: 100])
        try await database.cardPricingRepository.save([old])
        let provider = TCGDexCardPricingProvider(repository: database.cardPricingRepository,
            httpClient: PricingHTTPStub(data: Data(conflictingPrintings.utf8)))
        let cached = try #require(await provider.cachedPricing(cardID: "sv08-050", language: .italian))
        #expect(cached == CardmarketPrintingSafety.quarantine(old))
        let batch = try await database.cardPricingRepository.pricing(variantIDs: [base])
        #expect(batch == [cached])
        let language = try await database.cardPricingRepository.pricing(language: .italian)
        #expect(language == [cached])
        let raw = try await database.dbWriter.read { db in
            try CardPricingRecord.fetchOne(db, key: base).map(RecordMappers.domain(from:))
        }
        #expect(raw == old) // warm read is a projection, never a migration
        let fresh = try #require(await provider.refreshPricing(cardID: "sv08-050", language: .italian))
        #expect(fresh.cardmarketProductIDsByPrinting == [:])
        #expect(fresh.entries.allSatisfy { $0.market != .cardmarket })
        #expect(try await provider.cachedPricing(cardID: "sv08-050", language: .italian) == fresh)
        #expect(try await GRDBCardRepository(database: database).cardCount() == 3)
    }

    @Test
    func ordinaryReverseAndCoherentNamedProductAreNotQuarantined() throws {
        let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(conflictingPrintings
            .replacingOccurrences(of: "59.9", with: "0.02")
            .replacingOccurrences(of: "14.34", with: "0.02")
            .replacingOccurrences(of: "\"trend-holo\":0", with: "\"trend-holo\":0.09").utf8))
        #expect(!TCGDexMapper.cardmarketIdentityUnverified(detail))
        let price = try #require(TCGDexMapper.mapPricing(englishDetail: detail, language: .italian))
        #expect(price.cardmarketProductIDsByPrinting?["sv08-050_it-IT__reverse"] == 794947)
        #expect(price.cardmarketProductIDsByPrinting?["sv08-050_it-IT__normal+stamp-horizons"] == 794316)
        #expect(price.entries.contains { $0.market == .cardmarket && $0.low == 0.02 })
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
