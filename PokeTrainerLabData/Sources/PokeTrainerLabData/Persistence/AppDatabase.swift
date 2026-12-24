import Foundation
import GRDB
import PokeTrainerLabDomain

/// GRDB-backed persistence root. Owns the migrator and exposes the
/// Domain-shaped repositories. Two factories: `inMemory()` for tests and
/// `onDisk(at:)` for production.
public final class AppDatabase: @unchecked Sendable {
    public let dbWriter: DatabaseWriter
    let cardSearchCache: CardSearchCatalogCache
    /// Set when `onDisk(at:)` had to quarantine corrupt files to open
    /// at all. The database is then fresh/partial, so callers must
    /// not treat local absence as user deletion — in particular the
    /// iCloud sync engine gets ownership as unavailable for that
    /// launch instead of tombstoning the cloud copy.
    public let recovery: AppDatabaseRecovery?

    init(dbWriter: DatabaseWriter, recovery: AppDatabaseRecovery? = nil) throws {
        self.dbWriter = dbWriter
        self.recovery = recovery
        try AppDatabase.migrator.migrate(dbWriter)
        try dbWriter.write { try AnniversaryCatalogAliases.consolidateOwnership(in: $0) }
        cardSearchCache = CardSearchCatalogCache(writer: dbWriter)
    }

    /// In-memory store, ideal for tests. Schema identical to production.
    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(dbWriter: try DatabaseQueue())
    }

    /// Disk-backed store at the given file URL; the parent directory
    /// is created when missing. When the file predates the current
    /// schema, a consistent copy is written to `Backups/` beside it
    /// before the migrator runs; if that copy cannot be written this
    /// throws instead of migrating unprotected (see
    /// `DatabasePreMigrationBackup`).
    ///
    /// Corruption recovery: if opening fails and the file is provably
    /// not a readable SQLite database (integrity probe fails), the
    /// corrupt files are quarantined under `Quarantine/` beside the
    /// database — never deleted — and a fresh database is created;
    /// the returned database reports the recovery in `recovery`. A
    /// readable database that fails for another reason (migration,
    /// backup write, permissions, disk full) is left exactly as
    /// found and the error is rethrown, so the caller can fall back
    /// without destroying data a fixed build could still read.
    public static func onDisk(at url: URL) throws -> AppDatabase {
        try AppDatabaseRecovery.openOnDisk(at: url)
    }

    /// One strict open attempt, no recovery. Used by
    /// `AppDatabaseRecovery` for the first try and for the fresh
    /// database after quarantine.
    static func openOnDiskStrict(
        at url: URL, recovery: AppDatabaseRecovery? = nil
    ) throws -> AppDatabase {
        try DatabasePreMigrationBackup.backUpIfMigrationPending(databaseURL: url)
        let pool = try DatabasePool(path: url.path)
        return try AppDatabase(dbWriter: pool, recovery: recovery)
    }

    public func eraseAllRows() async throws {
        try await dbWriter.write { db in
            try db.execute(sql: "DELETE FROM card_pricing")
            try db.execute(sql: "DELETE FROM card_ownership")
            try db.execute(sql: "DELETE FROM pokemon_card")
            try db.execute(sql: "DELETE FROM card_set")
            try db.execute(sql: "DELETE FROM series")
        }
    }

    // MARK: - Repositories

    public lazy var cardSetRepository: CardSetRepository = GRDBCardSetRepository(database: self)
    public lazy var cardRepository: CardRepository = GRDBCardRepository(database: self)
    public lazy var cardOwnershipRepository: CardOwnershipRepository = GRDBCardOwnershipRepository(database: self)
    public lazy var cardPricingRepository: CardPricingRepository = GRDBCardPricingRepository(database: self)
    public lazy var seriesRepository: GRDBSeriesRepository = .init(database: self)

    // MARK: - Diagnostics

    /// Snapshot of one set row joined with its language localisation + the
    /// actual card count present in the DB. Used by the app's Home dashboard.
    public struct DiagnosticSetRow: Sendable, Hashable {
        public let setCode: String
        public let setName: String
        public let abbreviation: String
        public let seriesID: String
        public let language: String
        public let expectedCount: Int
        public let actualCount: Int
        public let hasLogo: Bool
        public let hasSymbol: Bool
    }

    /// Lightweight identity-only projection for read-only restore diagnostics.
    public func catalogVariantIDs() async throws -> Set<String> {
        try await dbWriter.read { db in
            Set(try String.fetchAll(db, sql: "SELECT DISTINCT variant_id FROM pokemon_card"))
        }
    }

    public func cardCount(language: String) async throws -> Int {
        try await dbWriter.read {
            try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM pokemon_card WHERE language = ?", arguments: [language]) ?? 0
        }
    }

    public func cardCountByLanguage() async throws -> [String: Int] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT language, COUNT(*) AS cnt FROM pokemon_card GROUP BY language"
            )
            return rows.reduce(into: [:]) { $0[$1["language"]] = $1["cnt"] }
        }
    }

    public func cardCountByProvider(language: String) async throws -> [String: Int] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT source_provider AS provider, COUNT(*) AS cnt
                FROM pokemon_card WHERE language = ? GROUP BY source_provider
                """,
                arguments: [language]
            )
            return rows.reduce(into: [:]) { $0[$1["provider"]] = $1["cnt"] }
        }
    }

    public func seriesCount() async throws -> Int {
        try await dbWriter.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM series") ?? 0 }
    }

    public func setsCount(language: String) async throws -> Int {
        try await dbWriter.read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM card_set WHERE language = ?",
                arguments: [language]
            ) ?? 0
        }
    }

    public func diagnosticSetRows(language: String) async throws -> [DiagnosticSetRow] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT
                    cs.code AS code,
                    cs.name AS name,
                    cs.abbreviation AS abbreviation,
                    cs.series_id AS series_id,
                    cs.records_count AS expected,
                    cs.symbol_url AS symbol_url,
                    cs.logo_url AS logo_url,
                    (
                        SELECT COUNT(*) FROM pokemon_card pc
                        WHERE pc.set_code = cs.code AND pc.language = cs.language
                    ) AS actual
                FROM card_set cs
                WHERE cs.language = ?
                ORDER BY cs.sort_order DESC
                """,
                arguments: [language]
            )
            return rows.map { row in
                DiagnosticSetRow(
                    setCode: row["code"],
                    setName: row["name"],
                    abbreviation: row["abbreviation"],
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

    // MARK: - Home dashboard aggregates (language-scoped, no catalog load)

    public struct SeriesProgressRow: Sendable, Hashable {
        public let seriesID: String
        public let totalCards: Int
        public let ownedCards: Int
    }

    public func ownedCardCount(language: String) async throws -> Int {
        try await dbWriter.read { db in
            try Int.fetchOne(
                db,
                sql: """
                SELECT COUNT(*) FROM pokemon_card pc
                JOIN card_ownership co ON co.variant_id = pc.id AND co.copies_count > 0
                WHERE pc.language = ?
                """,
                arguments: [language]
            ) ?? 0
        }
    }

    public func seriesProgressRows(language: String) async throws -> [SeriesProgressRow] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT cs.series_id AS series_id,
                       COUNT(pc.id) AS total,
                       SUM(CASE WHEN co.copies_count > 0 THEN 1 ELSE 0 END) AS owned
                FROM card_set cs
                LEFT JOIN pokemon_card pc ON pc.set_code = cs.code AND pc.language = cs.language
                LEFT JOIN card_ownership co ON co.variant_id = pc.id
                WHERE cs.language = ?
                GROUP BY cs.series_id
                ORDER BY cs.series_id
                """,
                arguments: [language]
            )
            return rows.map {
                SeriesProgressRow(seriesID: $0["series_id"], totalCards: $0["total"] ?? 0, ownedCards: $0["owned"] ?? 0)
            }
        }
    }

    /// Most recent set (by sort order) containing owned cards, falling back to
    /// the most recent set with card artwork. `nil` when the catalog is empty.
    public func featuredSetCode(language: String) async throws -> String? {
        try await dbWriter.read { db in
            if let owned = try String.fetchOne(
                db,
                sql: """
                SELECT cs.code FROM card_set cs
                JOIN pokemon_card pc ON pc.set_code = cs.code AND pc.language = cs.language
                JOIN card_ownership co ON co.variant_id = pc.id AND co.copies_count > 0
                WHERE cs.language = ?
                ORDER BY cs.sort_order DESC LIMIT 1
                """,
                arguments: [language]
            ) {
                return owned
            }
            return try String.fetchOne(
                db,
                sql: """
                SELECT cs.code FROM card_set cs
                JOIN pokemon_card pc ON pc.set_code = cs.code AND pc.language = cs.language
                WHERE cs.language = ? AND pc.image_front IS NOT NULL
                ORDER BY cs.sort_order DESC LIMIT 1
                """,
                arguments: [language]
            )
        }
    }

    /// Owned copies aggregated by deck-limit identity across all printings.
    public func ownedCopiesByDeckLimitID() async throws -> [String: Int] {
        try await dbWriter.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT pc.deck_limit_id AS deck_limit_id, SUM(co.copies_count) AS copies
                FROM card_ownership co
                JOIN pokemon_card pc ON pc.id = co.variant_id
                WHERE co.copies_count > 0
                GROUP BY pc.deck_limit_id
                """
            )
            return rows.reduce(into: [:]) { $0[$1["deck_limit_id"]] = $1["copies"] ?? 0 }
        }
    }
}
