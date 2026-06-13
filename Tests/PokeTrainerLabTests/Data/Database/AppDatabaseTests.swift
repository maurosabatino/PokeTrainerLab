import GRDB
import XCTest
@testable import PokeTrainerLab

final class AppDatabaseTests: XCTestCase {
    func test_makeEmpty_doesNotThrow() throws {
        XCTAssertNoThrow(try AppDatabase.makeEmpty())
    }

    func test_insertAndFetch_seriesRecord() throws {
        let db = try AppDatabase.makeEmpty()
        let record = SeriesRecord(id: "scarlet_violet", namesJSON: #"{"it-IT":"Scarlatto e Violetto"}"#, sortOrder: 0)

        try db.dbWriter.write { try record.insert($0) }

        let fetched = try db.dbWriter.read { try SeriesRecord.fetchOne($0, key: "scarlet_violet") }
        XCTAssertEqual(fetched?.id, "scarlet_violet")
        XCTAssertEqual(fetched?.sortOrder, 0)
    }

    func test_insertAndFetch_cardSetRecord() throws {
        let db = try AppDatabase.makeEmpty()
        let series = SeriesRecord(id: "scarlet_violet", namesJSON: "{}", sortOrder: 0)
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

        try db.dbWriter.write { db in
            try series.insert(db)
            try set.insert(db)
        }

        let fetched = try db.dbWriter.read { try CardSetRecord.fetchOne($0, key: "sv10") }
        XCTAssertEqual(fetched?.code, "sv10")
        XCTAssertEqual(fetched?.mainSetCount, 236)
    }

    func test_insertAndFetch_cardSetLanguageRecord() throws {
        let db = try AppDatabase.makeEmpty()
        let series = SeriesRecord(id: "scarlet_violet", namesJSON: "{}", sortOrder: 0)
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
        let language = CardSetLanguageRecord(
            setCode: "sv10",
            language: "it-IT",
            name: "Rivali Predestinati",
            maliePath: "v0.1.9.12/sv10.it-IT.json",
            malieHash: "a902e1b2",
            logoURL: nil
        )

        try db.dbWriter.write { db in
            try series.insert(db)
            try set.insert(db)
            try language.insert(db)
        }

        let fetched = try db.dbWriter.read {
            try CardSetLanguageRecord.filter(Column("set_code") == "sv10" && Column("language") == "it-IT").fetchOne($0)
        }
        XCTAssertEqual(fetched?.name, "Rivali Predestinati")
    }

    func test_insertAndFetch_cardOwnershipRecord() throws {
        let db = try AppDatabase.makeEmpty()
        let ownership = CardOwnershipRecord(variantID: "abc123", regularCount: 2, foilCount: 1, etchedCount: 0)

        try db.dbWriter.write { try ownership.insert($0) }

        let fetched = try db.dbWriter.read { try CardOwnershipRecord.fetchOne($0, key: "abc123") }
        XCTAssertEqual(fetched?.regularCount, 2)
        XCTAssertEqual(fetched?.foilCount, 1)
    }

    func test_foreignKeyConstraint_cardSetWithoutSeriesThrows() throws {
        let db = try AppDatabase.makeEmpty()
        let set = CardSetRecord(
            code: "sv10",
            seriesID: "nonexistent_series",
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

        XCTAssertThrowsError(try db.dbWriter.write { try set.insert($0) })
    }
}
