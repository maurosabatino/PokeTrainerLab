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
            cardDataJSON: #"{"stub":"data"}"#,
            sourceProvider: "malie"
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
