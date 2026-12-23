import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class CardmarketPrintingProductIDsTests: XCTestCase {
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
        return try XCTUnwrap(TCGDexMapper.mapPricing(englishDetail: detail, language: language))
    }

    func testBulbasaurMapsSharedRegularAndReverseSeparatelyFromStampedVariant() throws {
        let rows = """
        [
          {"type":"reverse","size":"standard","stamp":["30th-pokeday"],"thirdParty":{"cardmarket":871308},
           "pricing":{"cardmarket":{"idProduct":871308}}},
          {"type":"normal","size":"standard","thirdParty":{"cardmarket":851072}},
          {"type":"reverse","size":"standard","pricing":{"cardmarket":{"idProduct":851072}}}
        ]
        """
        let ids = try XCTUnwrap(pricing(rows).cardmarketProductIDsByPrinting)
        XCTAssertEqual(ids, [
            "me01-001_it-IT": 851072,
            "me01-001_it-IT__reverse": 851072,
            "me01-001_it-IT__reverse+stamp-30th-pokeday": 871308
        ])
        let dto = try detail(rows)
        let catalog = TCGDexMapper.mapCards(
            englishDetail: dto, localizedDetail: dto,
            language: language, fallbackSetCode: "me01", fallbackSetAbbreviation: "MEG"
        )
        XCTAssertEqual(Set(ids.keys), Set(catalog.map(\.identity.variantID)))
    }

    func testConflictingFieldsAndDuplicateNormalizedRowsDoNotGuess() throws {
        let rows = """
        [
          {"type":"normal","thirdParty":{"cardmarket":851072},"pricing":{"cardmarket":{"idProduct":871308}}},
          {"type":"reverse","thirdParty":{"cardmarket":851072}},
          {"type":"reverse","size":"standard","thirdParty":{"cardmarket":871308}},
          {"type":"holo","thirdParty":{"cardmarket":0}}
        ]
        """
        XCTAssertEqual(try pricing(rows).cardmarketProductIDsByPrinting, [:])
        XCTAssertEqual(try pricing("[]").cardmarketProductIDsByPrinting, [:])
        XCTAssertNil(try pricing(nil).cardmarketProductIDsByPrinting)
    }

    func testPriceLessDetailStillRetainsVerifiedProductID() throws {
        let detail = """
        {"id":"30th-154","localId":"154","name":"Gengar ex",
         "variants_detailed":[{"type":"holo","stamp":["30th-anniversary"],"thirdParty":{"cardmarket":908355}}]}
        """
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(detail.utf8))
        let mapped = try XCTUnwrap(TCGDexMapper.mapPricing(englishDetail: dto, language: language))
        XCTAssertEqual(mapped.cardmarketProductIDsByPrinting, ["30th-154_it-IT": 908355])
        XCTAssertTrue(mapped.entries.isEmpty)
    }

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
        XCTAssertEqual(actual, populated)
        XCTAssertEqual(known, empty)
        XCTAssertNotNil(legacy)
        XCTAssertNil(legacy?.cardmarketProductIDsByPrinting)
    }

    func testJapaneseVerifiedProductIdentifiersFromProvider() throws {
        let examples: [(String, Int, Int?)] = [("M6a-131", 908309, nil), ("M6-001", 899786, 403029), ("M5-001", 888185, 391089)]
        for (remoteID, marketID, blueprintID) in examples {
            let data = try FixtureLoader.data("tcgdex_card_\(remoteID)_ja")
            let detail = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: data)
            let price = try XCTUnwrap(TCGDexMapper.mapPricing(englishDetail: detail, language: .japanese))
            let id = remoteID + "_ja-JP"
            XCTAssertEqual(price.cardmarketProductIDsByPrinting?[id], marketID)
            XCTAssertEqual(price.cardTraderBlueprintIDsByPrinting?[id], blueprintID)
        }
    }

    func testCardTraderConflictingNormalizedRowsNeverGuess() throws {
        let rows = """
        [{"type":"normal","thirdParty":{"cardtrader":100}},
         {"type":"normal","size":"standard","thirdParty":{"cardtrader":200}},
         {"type":"reverse","thirdParty":{"cardtrader":300}}]
        """
        XCTAssertEqual(try pricing(rows).cardTraderBlueprintIDsByPrinting, ["me01-001_it-IT__reverse": 300])
        XCTAssertNil(try pricing(nil).cardTraderBlueprintIDsByPrinting)
    }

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
        XCTAssertEqual(current?.cardTraderBlueprintIDsByPrinting, [value.variantID: 12345])
        XCTAssertEqual(legacy?.cardmarketProductIDsByPrinting, [:])
        XCTAssertNil(legacy?.cardTraderBlueprintIDsByPrinting)
    }

}
