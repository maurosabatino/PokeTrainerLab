import GRDB
import Foundation
import PokeTrainerLabDomain

public enum CatalogSnapshotSeedResult: Equatable, Sendable {
    case skippedExisting
    case seeded(series: Int, sets: Int, cards: Int, quarantinedCards: Int)
}

/// Start only on a cold empty catalogue. Existing data acts as the idempotent
/// checkpoint, committed atomically with the only writes to public catalog
/// tables. No migration or external per-launch flag is needed.
public enum CatalogSnapshotSeeder {
    public static func seedBundledIfEmpty(in database: AppDatabase) async throws -> CatalogSnapshotSeedResult {
        try Task.checkCancellation()
        // Fast warm path: don't even load/hash the bundle on subsequent launches.
        guard try await database.dbWriter.read({ try catalogIsEmpty($0) }) else { return .skippedExisting }
        let reader = try CatalogSnapshotReader.bundled()
        // Rechecks under the writer lock; two callers cannot both insert.
        return try await reader.seedIfEmpty(in: database)
    }

    /// Reconcile the versioned public baseline once per revision, inside
    /// the same transaction as the checkpoint. Live provider rows, personal
    /// metadata, ownership and pricing remain untouched.
    public static func refreshBundledIfNeeded(in database: AppDatabase) async throws -> CatalogSnapshotRefreshResult {
        try Task.checkCancellation()
        let revision = try CatalogSnapshotReader.bundledRevision()
        let unchanged = try await database.dbWriter.read { db in
            try String.fetchOne(db, sql: "SELECT revision FROM catalog_bundle_state WHERE id = 'paper'") == revision
                && !(try catalogIsEmpty(db))
        }
        guard !unchanged else { return .unchanged(revision: revision) }
        return try await CatalogSnapshotReader.bundled().mergeMissing(in: database, revision: revision)
    }

    /// Readiness is distinct from live provider sync completeness. This cheap
    /// existence test supports explicit offline/partial continuation on errors.
    public static func hasLocalCatalog(in database: AppDatabase, language: CardLanguage) async throws -> Bool {
        try await database.dbWriter.read { db in
            try Bool.fetchOne(db, sql: """
                SELECT EXISTS (SELECT 1 FROM card_set WHERE language = ?)
                AND EXISTS (SELECT 1 FROM pokemon_card WHERE language = ?)
                """, arguments: [language.identifier, language.identifier]) == true
        }
    }

    static func catalogIsEmpty(_ db: Database) throws -> Bool {
        try Bool.fetchOne(db, sql: """
            SELECT NOT EXISTS (SELECT 1 FROM series)
            AND NOT EXISTS (SELECT 1 FROM card_set)
            AND NOT EXISTS (SELECT 1 FROM pokemon_card)
            """) == true
    }
}

public enum CatalogSnapshotRefreshResult: Equatable, Sendable {
    case unchanged(revision: String)
    case merged(revision: String, series: Int, sets: Int, cards: Int, quarantinedCards: Int)
}
