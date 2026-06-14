import GRDB
import XCTest
@testable import PokeTrainerLab

final class GRDBRecordTests: XCTestCase {
    private var database: AppDatabase!

    override func setUpWithError() throws {
        database = try AppDatabase.makeEmpty()
        try seedSeries()
        try seedCardSet()
    }

    // MARK: - PokemonCardRecord

    func test_pokemonCardRecord_insertAndFetch_roundTrip() throws {
        let record = PokemonCardRecord(
            id: "variant_001",
            setCode: "sv10",
            language: "it-IT",
            deckLimitID: "Pikachu",
            name: "Pikachu",
            cardType: "pokemon",
            regulationMark: "H",
            foilType: nil,
            foilMask: nil,
            cardDataJSON: #"{"stub":"data"}"#
        )

        try database.dbWriter.write { try record.insert($0) }

        let fetched = try database.dbWriter.read {
            try PokemonCardRecord
                .filter(Column("id") == "variant_001" && Column("language") == "it-IT")
                .fetchOne($0)
        }
        XCTAssertEqual(fetched?.id, "variant_001")
        XCTAssertEqual(fetched?.deckLimitID, "Pikachu")
        XCTAssertEqual(fetched?.cardDataJSON, #"{"stub":"data"}"#)
    }

    // MARK: - CardOwnershipRecord upsert

    func test_cardOwnershipRecord_upsert_updatesExisting() throws {
        var initial = CardOwnershipRecord(variantID: "variant_001", regularCount: 1, foilCount: 0, etchedCount: 0)
        try database.dbWriter.write { try initial.insert($0) }

        var updated = CardOwnershipRecord(variantID: "variant_001", regularCount: 3, foilCount: 1, etchedCount: 0)
        try database.dbWriter.write { try updated.upsert($0) }

        let fetched = try database.dbWriter.read { try CardOwnershipRecord.fetchOne($0, key: "variant_001") }
        XCTAssertEqual(fetched?.regularCount, 3)
        XCTAssertEqual(fetched?.foilCount, 1)
    }

    func test_cardOwnershipRecord_upsert_insertsWhenMissing() throws {
        var record = CardOwnershipRecord(variantID: "new_variant", regularCount: 2, foilCount: 0, etchedCount: 0)
        try database.dbWriter.write { try record.upsert($0) }

        let fetched = try database.dbWriter.read { try CardOwnershipRecord.fetchOne($0, key: "new_variant") }
        XCTAssertEqual(fetched?.regularCount, 2)
    }

    // MARK: - Helpers

    private func seedSeries() throws {
        let series = SeriesRecord(id: "scarlet_violet", namesJSON: "{}", sortOrder: 0)
        try database.dbWriter.write { try series.insert($0) }
    }

    private func seedCardSet() throws {
        let set = CardSetRecord(
            code: "sv10",
            seriesID: "scarlet_violet",
            abbr: "DRI",
            releaseDate: "2025-05-30",
            type: "main",
            mainSetCount: 236,
            masterSetVariantsJSON: "[]",
            isPrerelease: false,
            symbolURL: nil,
            syncVersion: 1,
            sortOrder: 0
        )
        try database.dbWriter.write { try set.insert($0) }
    }
}
