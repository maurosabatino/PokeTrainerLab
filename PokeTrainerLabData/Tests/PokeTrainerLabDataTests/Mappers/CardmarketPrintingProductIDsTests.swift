import GRDB
import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class CardmarketPrintingProductIDsTests {
    private let language = CardLanguage.appDefault

    private func detail(_ variants: String?) throws -> TCGDexCardDetailDTO {
        let detailedField = variants.map { ",\"variants_detailed\":\($0)" } ?? ""
        let json = """
        {"id":"me01-001","localId":"001","name":"Bulbasaur","category":"Pokemon",
         "variants":{"normal":true,"reverse":true},
         "pricing":{"cardmarket":{"idProduct":851072,"avg":0.1,"unit":"EUR"}}\(detailedField)}
        """
        return try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(json.utf8))
    }

    private func pricing(_ variants: String?) throws -> CardPricing {
        let detail = try detail(variants)
        return try #require(TCGDexMapper.mapPricing(englishDetail: detail, language: language))
    }

    @Test
    func testBulbasaurMapsSharedRegularAndReverseSeparatelyFromStampedVariant() throws {
        let rows = """
        [
          {"type":"reverse","size":"standard","stamp":["30th-pokeday"],"thirdParty":{"cardmarket":871308},
           "pricing":{"cardmarket":{"idProduct":871308}}},
          {"type":"normal","size":"standard","thirdParty":{"cardmarket":851072}},
          {"type":"reverse","size":"standard","pricing":{"cardmarket":{"idProduct":851072}}}
        ]
        """
        let ids = try #require(pricing(rows).cardmarketProductIDsByPrinting)
        #expect(ids == [
            "me01-001_it-IT": 851072,
            "me01-001_it-IT__reverse": 851072,
            "me01-001_it-IT__reverse+stamp-30th-pokeday": 871308
        ])
        let dto = try detail(rows)
        let catalog = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: language, fallbackSetCode: "me01", fallbackSetAbbreviation: "MEG"
        )
        #expect(Set(ids.keys) == Set(catalog.map(\.identity.variantID)))
    }

    @Test
    func testConflictingFieldsAndDuplicateNormalizedRowsDoNotGuess() throws {
        let rows = """
        [
          {"type":"normal","thirdParty":{"cardmarket":851072},"pricing":{"cardmarket":{"idProduct":871308}}},
          {"type":"reverse","thirdParty":{"cardmarket":851072}},
          {"type":"reverse","size":"standard","thirdParty":{"cardmarket":871308}},
          {"type":"holo","thirdParty":{"cardmarket":0}}
        ]
        """
        #expect((try pricing(rows).cardmarketProductIDsByPrinting) == [:])
        #expect((try pricing("[]").cardmarketProductIDsByPrinting) == [:])
        #expect((try pricing(nil).cardmarketProductIDsByPrinting) == nil)
    }

    @Test
    func testPriceLessDetailStillRetainsVerifiedProductID() throws {
        let detail = """
        {"id":"30th-154","localId":"154","name":"Gengar ex",
         "variants_detailed":[{"type":"holo","stamp":["30th-anniversary"],"thirdParty":{"cardmarket":908355}}]}
        """
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(detail.utf8))
        let mapped = try #require(TCGDexMapper.mapPricing(englishDetail: dto, language: language))
        #expect((mapped.cardmarketProductIDsByPrinting) == ["30th-154_it-IT": 908355])
        #expect(mapped.entries.isEmpty)
    }

    @Test
    func testV5UpgradePreservesOldPricesAndRoundTripsNilEmptyAndPopulatedMaps() async throws {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v5")
        try await queue.write { db in
            try db.execute(sql: """
            INSERT INTO card_pricing (variant_id, language, source_provider, entries_json)
            VALUES ('legacy_it-IT', 'it-IT', 'tcgDex', '[]')
            """)
        }
        let db = try AppDatabase(dbWriter: queue)
        let populated = try pricing("[{\"type\":\"normal\",\"thirdParty\":{\"cardmarket\":851072}}]")
        let empty = CardPricing(
            variantID: "known_it-IT", language: language, sourceProvider: .tcgDex,
            entries: [], cardmarketProductIDsByPrinting: [:]
        )
        try await db.cardPricingRepository.save([populated, empty])
        let reopened = try AppDatabase(dbWriter: queue)
        let actual = try await reopened.cardPricingRepository.pricing(for: populated.variantID)
        let known = try await reopened.cardPricingRepository.pricing(for: empty.variantID)
        let legacy = try await reopened.cardPricingRepository.pricing(for: "legacy_it-IT")
        #expect(actual == populated)
        #expect(known == empty)
        #expect(legacy != nil)
        #expect((legacy?.cardmarketProductIDsByPrinting) == nil)
    }

    @Test
    func testJapaneseVerifiedProductIdentifiersFromProvider() throws {
        let examples: [(String, Int, Int?)] = [("M6a-131", 908309, nil), ("M6-001", 899786, 403029), ("M5-001", 888185, 391089)]
        for (remoteID, marketID, blueprintID) in examples {
            let data = try FixtureLoader.data("tcgdex_card_\(remoteID)_ja")
            let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: data)
            let price = try #require(TCGDexMapper.mapPricing(englishDetail: detail, language: .japanese))
            let id = remoteID + "_ja-JP"
            #expect((price.cardmarketProductIDsByPrinting?[id]) == marketID)
            #expect((price.cardTraderBlueprintIDsByPrinting?[id]) == blueprintID)
        }
    }

    @Test
    func testCardTraderConflictingNormalizedRowsNeverGuess() throws {
        let rows = """
        [{"type":"normal","thirdParty":{"cardtrader":100}},
         {"type":"normal","size":"standard","thirdParty":{"cardtrader":200}},
         {"type":"reverse","thirdParty":{"cardtrader":300}}]
        """
        #expect((try pricing(rows).cardTraderBlueprintIDsByPrinting) == ["me01-001_it-IT__reverse": 300])
        #expect((try pricing(nil).cardTraderBlueprintIDsByPrinting) == nil)
    }

    @Test
    func testV8PreservesOldSnapshotAndPersistsBlueprintMap() async throws {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v7")
        try await queue.write { db in
            try db.execute(sql: """
            INSERT INTO card_pricing (variant_id, language, source_provider, entries_json, cardmarket_product_ids_json)
            VALUES ('legacy_it-IT', 'it-IT', 'tcgDex', '[]', '{}')
            """)
        }
        let db = try AppDatabase(dbWriter: queue)
        let value = try pricing("[{\"type\":\"normal\",\"thirdParty\":{\"cardtrader\":12345}}]")
        try await db.cardPricingRepository.save([value])
        let reopened = try AppDatabase(dbWriter: queue)
        let current = try await reopened.cardPricingRepository.pricing(for: value.variantID)
        let legacy = try await reopened.cardPricingRepository.pricing(for: "legacy_it-IT")
        #expect((current?.cardTraderBlueprintIDsByPrinting) == [value.variantID: 12345])
        #expect((legacy?.cardmarketProductIDsByPrinting) == [:])
        #expect((legacy?.cardTraderBlueprintIDsByPrinting) == nil)
    }

    private let legacyMaps = """
        {"cardTrader":{"ADV1-001_ja-JP":137985,"ADV1-001_ja-JP__normal+subtype-unlimited":137985},
         "cardmarket":{"ADV1-001_ja-JP":784485,"ADV1-001_ja-JP__normal+subtype-unlimited":784485}}
        """

    private func cachedPricing(
        cardmarket: String?, cardTrader: String?
    ) -> CardPricing {
        RecordMappers.domain(from: CardPricingRecord(
            variantID: "ADV1-001_ja-JP", language: "ja-JP", sourceProvider: "tcgDex",
            refreshedAt: nil, entriesJSON: "[]",
            cardmarketProductIDsJSON: cardmarket, cardTraderBlueprintIDsJSON: cardTrader
        ))
    }

    @Test
    func legacyMarketMapsRecoverBothProvidersWithoutInventingVariantKeys() {
        let result = cachedPricing(cardmarket: legacyMaps, cardTrader: nil)
        #expect(result.cardmarketProductIDsByPrinting == [
            "ADV1-001_ja-JP": 784485, "ADV1-001_ja-JP__normal+subtype-unlimited": 784485
        ])
        #expect(result.cardTraderBlueprintIDsByPrinting == [
            "ADV1-001_ja-JP": 137985, "ADV1-001_ja-JP__normal+subtype-unlimited": 137985
        ])
        #expect(result.cardmarketProductIDsByPrinting?["ADV1-001_ja-JP__reverse"] == nil)
        #expect(result.cardTraderBlueprintIDsByPrinting?["ADV1-001_ja-JP__reverse"] == nil)
    }

    @Test
    func explicitModernMapsWinIncludingEmptyMapsAndConflicts() {
        let flat = cachedPricing(
            cardmarket: "{\"ADV1-001_ja-JP\":123}", cardTrader: "{\"ADV1-001_ja-JP\":456}"
        )
        #expect(flat.cardmarketProductIDsByPrinting == ["ADV1-001_ja-JP": 123])
        #expect(flat.cardTraderBlueprintIDsByPrinting == ["ADV1-001_ja-JP": 456])
        let conflicting = cachedPricing(cardmarket: legacyMaps, cardTrader: "{\"ADV1-001_ja-JP\":456}")
        #expect(conflicting.cardTraderBlueprintIDsByPrinting == ["ADV1-001_ja-JP": 456])
        #expect(conflicting.cardmarketProductIDsByPrinting?["ADV1-001_ja-JP"] == 784485)
        let empty = cachedPricing(cardmarket: legacyMaps, cardTrader: "{}")
        #expect(empty.cardTraderBlueprintIDsByPrinting == [:])
        #expect(cachedPricing(cardmarket: "{}", cardTrader: nil).cardmarketProductIDsByPrinting == [:])
    }

    @Test
    func missingAndCorruptMapsFailClosedWithoutCrossProviderBorrowing() {
        let missing = cachedPricing(cardmarket: nil, cardTrader: nil)
        #expect(missing.cardmarketProductIDsByPrinting == nil)
        #expect(missing.cardTraderBlueprintIDsByPrinting == nil)
        let corrupt = cachedPricing(cardmarket: "{", cardTrader: "[]")
        #expect(corrupt.cardmarketProductIDsByPrinting == [:])
        #expect(corrupt.cardTraderBlueprintIDsByPrinting == [:])
        let recover = cachedPricing(cardmarket: legacyMaps, cardTrader: "[]")
        #expect(recover.cardTraderBlueprintIDsByPrinting?["ADV1-001_ja-JP"] == 137985)
        let badMarket = cachedPricing(
            cardmarket: """
                {"cardmarket":{"ADV1-001_ja-JP":"bad"},"cardTrader":{"ADV1-001_ja-JP":137985}}
                """,
            cardTrader: nil
        )
        #expect(badMarket.cardmarketProductIDsByPrinting == [:])
        #expect(badMarket.cardTraderBlueprintIDsByPrinting == ["ADV1-001_ja-JP": 137985])
        let badTrader = cachedPricing(
            cardmarket: """
                {"cardmarket":{"ADV1-001_ja-JP":784485},"cardTrader":{"ADV1-001_ja-JP":"bad"}}
                """,
            cardTrader: nil
        )
        #expect(badTrader.cardmarketProductIDsByPrinting == ["ADV1-001_ja-JP": 784485])
        #expect(badTrader.cardTraderBlueprintIDsByPrinting == nil)
    }

    @Test
    func legacyCacheReadAndModernRoundTripThroughRepository() async throws {
        let queue = try DatabaseQueue()
        let database = try AppDatabase(dbWriter: queue)
        let json = legacyMaps
        try await queue.write { db in
            try db.execute(sql: """
                INSERT INTO card_pricing
                    (variant_id, language, source_provider, entries_json, cardmarket_product_ids_json)
                VALUES ('ADV1-001_ja-JP', 'ja-JP', 'tcgDex', '[]', ?)
                """, arguments: [json])
        }
        let restored = try #require(
            await database.cardPricingRepository.pricing(for: "ADV1-001_ja-JP")
        )
        #expect(restored.cardmarketProductIDsByPrinting?["ADV1-001_ja-JP"] == 784485)
        #expect(restored.cardTraderBlueprintIDsByPrinting?["ADV1-001_ja-JP"] == 137985)
        try await database.cardPricingRepository.save([restored])
        let roundTrip = try await database.cardPricingRepository.pricing(for: "ADV1-001_ja-JP")
        #expect(roundTrip == restored)
        try await queue.read { db in
            let record = try CardPricingRecord.fetchOne(db)
            let row = try #require(record)
            let marketJSON = try #require(row.cardmarketProductIDsJSON)
            let traderJSON = try #require(row.cardTraderBlueprintIDsJSON)
            #expect(try JSONDecoder().decode([String: Int].self, from: Data(marketJSON.utf8)) == restored.cardmarketProductIDsByPrinting)
            #expect(try JSONDecoder().decode([String: Int].self, from: Data(traderJSON.utf8)) == restored.cardTraderBlueprintIDsByPrinting)
        }
    }


}
