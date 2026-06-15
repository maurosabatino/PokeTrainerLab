import Foundation
import GRDB

final class AppDatabase {
    let dbWriter: DatabaseWriter

    private init(dbWriter: DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
    }

    static func makeShared() throws -> AppDatabase {
        let fileManager = FileManager.default
        let appSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directoryURL = appSupportURL.appendingPathComponent("PokeTrainerLab", isDirectory: true)
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let dbURL = directoryURL.appendingPathComponent("poketrainerlab.sqlite")
        let pool = try DatabasePool(path: dbURL.path)
        return try AppDatabase(dbWriter: pool)
    }

    static func makeEmpty() throws -> AppDatabase {
        let queue = try DatabaseQueue()
        return try AppDatabase(dbWriter: queue)
    }

    func resetAndRemigrate() throws {
        try dbWriter.erase()
        try migrator.migrate(dbWriter)
    }

    func cardCountBySetCode(language: String) async throws -> [String: Int] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT set_code, COUNT(*) AS cnt FROM pokemonCard WHERE language = ? GROUP BY set_code",
                arguments: [language]
            )
            var result: [String: Int] = [:]
            for row in rows {
                let code: String = row["set_code"]
                let count: Int = row["cnt"]
                result[code] = count
            }
            return result
        }
    }

    // MARK: - Diagnostics

    struct DiagnosticSetRow: Hashable {
        let setCode: String
        let setName: String
        let abbreviation: String
        let seriesID: String
        let language: String
        let expectedCount: Int
        let actualCount: Int
        let hasLogo: Bool
        let hasSymbol: Bool
    }

    func cardCountByLanguage() async throws -> [String: Int] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT language, COUNT(*) AS cnt FROM pokemonCard GROUP BY language"
            )
            return rows.reduce(into: [:]) { $0[$1["language"]] = $1["cnt"] }
        }
    }

    func cardCountByProvider(language: String) async throws -> [String: Int] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT source_provider AS provider, COUNT(*) AS cnt
                FROM pokemonCard WHERE language = ? GROUP BY source_provider
                """,
                arguments: [language]
            )
            return rows.reduce(into: [:]) { $0[$1["provider"]] = $1["cnt"] }
        }
    }

    func seriesCount() async throws -> Int {
        try await dbWriter.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM series") ?? 0 }
    }

    func setsCount(language: String) async throws -> Int {
        try await dbWriter.read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM cardSetLanguage WHERE language = ?",
                arguments: [language]
            ) ?? 0
        }
    }

    // Joins cardSet + cardSetLanguage + COUNT(pokemonCard) for the requested language.
    // Used by the Home diagnostic dashboard to verify ingestion coverage per set.
    func diagnosticSetRows(language: String) async throws -> [DiagnosticSetRow] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT
                    cs.code AS code,
                    csl.name AS name,
                    cs.abbr AS abbr,
                    cs.series_id AS series_id,
                    cs.main_set_count AS expected,
                    cs.symbol_url AS symbol_url,
                    csl.logo_url AS logo_url,
                    (
                        SELECT COUNT(*) FROM pokemonCard pc
                        WHERE pc.set_code = cs.code AND pc.language = csl.language
                    ) AS actual
                FROM cardSet cs
                JOIN cardSetLanguage csl ON csl.set_code = cs.code
                WHERE csl.language = ?
                ORDER BY cs.sort_order DESC
                """,
                arguments: [language]
            )
            return rows.map { row in
                DiagnosticSetRow(
                    setCode: row["code"],
                    setName: row["name"],
                    abbreviation: row["abbr"],
                    seriesID: row["series_id"],
                    language: language,
                    expectedCount: row["expected"] ?? 0,
                    actualCount: row["actual"] ?? 0,
                    hasLogo: (row["logo_url"] as String?)?.isEmpty == false,
                    hasSymbol: (row["symbol_url"] as String?)?.isEmpty == false
                )
            }
        }
    }

    private var migrator: DatabaseMigrator {
        var dbMigrator = DatabaseMigrator()
        #if DEBUG
        dbMigrator.eraseDatabaseOnSchemaChange = true
        #endif
        dbMigrator.registerMigration("v1") { db in
            try db.create(table: "series") { td in
                td.primaryKey("id", .text)
                td.column("namesJSON", .text).notNull()
                td.column("sortOrder", .integer).notNull()
            }

            try db.create(table: "cardSet") { td in
                td.primaryKey("code", .text)
                td.column("series_id", .text).notNull().references("series", onDelete: .cascade)
                td.column("abbr", .text).notNull()
                td.column("release_date", .text).notNull()
                td.column("type", .text).notNull()
                td.column("main_set_count", .integer).notNull()
                td.column("master_set_variants_json", .text).notNull()
                td.column("is_prerelease", .boolean).notNull()
                td.column("symbol_url", .text)
                td.column("sync_version", .integer).notNull()
                td.column("sort_order", .integer).notNull()
            }

            try db.create(table: "cardSetLanguage") { td in
                td.primaryKey(["set_code", "language"])
                td.column("set_code", .text).notNull().references("cardSet", onDelete: .cascade)
                td.column("language", .text).notNull()
                td.column("name", .text).notNull()
                td.column("malie_path", .text).notNull()
                td.column("malie_hash", .text).notNull()
                td.column("logo_url", .text)
            }

            try db.create(table: "pokemonCard") { td in
                td.column("id", .text).notNull()
                td.column("set_code", .text).notNull().references("cardSet", onDelete: .cascade)
                td.column("language", .text).notNull()
                td.column("deck_limit_id", .text).notNull()
                td.column("name", .text).notNull()
                td.column("card_type", .text).notNull()
                td.column("regulation_mark", .text)
                td.column("foil_type", .text)
                td.column("foil_mask", .text)
                td.column("card_data_json", .text).notNull()
                td.primaryKey(["id", "language"])
            }
            try db.create(
                index: "pokemonCard_set_code_language",
                on: "pokemonCard",
                columns: ["set_code", "language"]
            )
            try db.create(
                index: "pokemonCard_deck_limit_id",
                on: "pokemonCard",
                columns: ["deck_limit_id"]
            )
            try db.create(
                index: "pokemonCard_name",
                on: "pokemonCard",
                columns: ["name"]
            )
        }

        dbMigrator.registerMigration("v2") { db in
            try db.alter(table: "pokemonCard") { t in
                t.add(column: "source_provider", .text).notNull().defaults(to: "malie")
            }
        }

        return dbMigrator
    }
}
