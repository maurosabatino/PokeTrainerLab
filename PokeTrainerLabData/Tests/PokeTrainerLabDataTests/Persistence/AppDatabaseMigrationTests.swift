import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

/// Migration safety net: a database created at schema v1 and populated with
/// user data (ownership above all) must survive being reopened through
/// `AppDatabase`, which runs the full migrator. When a future v2 migration
/// is added, this test automatically exercises the real v1 -> v2 upgrade:
/// keep seeding at v1, never at the latest schema.
@Suite(.serialized)
final class AppDatabaseMigrationTests {
    @Test
    func test_reopeningPopulatedV1Database_preservesOwnershipAndCatalog() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptl-migration-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("poketrainerlab.sqlite")

        // Seed exactly schema v1, as shipped, with user + catalog data.
        do {
            let queue = try DatabaseQueue(path: databaseURL.path)
            try AppDatabase.migrator.migrate(queue, upTo: "v1")
            try await queue.write { db in
                try db.execute(
                    sql: "INSERT INTO series (id, name, sort_order) VALUES (?, ?, ?)",
                    arguments: ["sv", "Scarlet & Violet", 0]
                )
                try db.execute(
                    sql: """
                    INSERT INTO card_set (code, language, name, abbreviation, records_count, series_id)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    arguments: ["sv10", "en-US", "Destined Rivals", "DRI", 182, "sv"]
                )
                try db.execute(
                    sql: """
                    INSERT INTO pokemon_card (
                        id, language, set_code, name, card_type,
                        collector_number_full, collector_number_numerator,
                        variant_id, functional_card_id, deck_limit_id,
                        localized_name_key, source_provider
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    arguments: [
                        "sv10-001_en-US", "en-US", "sv10", "Bulbasaur", "pokemon",
                        "001/182", "001",
                        "sv10-001_en-US", "func_bulbasaur", "decklimit_pokemon_bulbasaur",
                        "loc_pokemon_bulbasaur", "tcgdex"
                    ]
                )
                try db.execute(
                    sql: "INSERT INTO card_ownership (variant_id, copies_count) VALUES (?, ?)",
                    arguments: ["sv10-001_en-US", 3]
                )
                try db.execute(
                    sql: "INSERT INTO card_ownership (variant_id, copies_count) VALUES (?, ?)",
                    arguments: ["sv10-001_it-IT", 1]
                )
                try db.execute(
                    sql: """
                    INSERT INTO card_pricing (variant_id, language, source_provider, entries_json)
                    VALUES (?, ?, ?, ?)
                    """,
                    arguments: ["sv10-001_en-US", "en-US", "tcgDex", "[]"]
                )
            }
        }

        // Reopen through the production factory: full migrator runs again.
        let database = try AppDatabase.onDisk(at: databaseURL)

        let ownership = try await database.cardOwnershipRepository.ownership(for: "sv10-001_en-US")
        #expect((ownership?.copiesCount) == 3)
        let italianOwnership = try await database.cardOwnershipRepository.ownership(for: "sv10-001_it-IT")
        #expect((italianOwnership?.copiesCount) == 1)
        let allOwnerships = try await database.cardOwnershipRepository.ownerships()
        #expect((allOwnerships.count) == 2)

        let card = try await database.cardRepository.card(id: "sv10-001_en-US", language: .english)
        #expect((card.name) == "Bulbasaur")
        #expect((card.language) == .english)

        let sets = try await database.cardSetRepository.sets(language: .english)
        #expect((sets.map(\.code)) == ["sv10"])

        let pricing = try await database.cardPricingRepository.pricing(for: "sv10-001_en-US")
        #expect(pricing != nil)

        let applied = try await database.dbWriter.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY rowid")
        }
        #expect(applied.contains("v1"), Comment(rawValue: "v1 must remain recorded as applied, got \(applied)"))
        #expect(applied.contains("v2"), Comment(rawValue: "v2 must run on a v1 database, got \(applied)"))
        #expect(applied.contains("v3"), Comment(rawValue: "v3 must run on a v1 database, got \(applied)"))
        // The pre-migration backup decides from this list; it must match
        // what the migrator actually applies, in order.
        #expect(applied == (AppDatabase.migrationIdentifiers))

        // Schema v2 backfill: migrated rows have unknown age (epoch), so
        // they lose sync conflicts against any real edit.
        #expect((ownership?.updatedAt) == Date(timeIntervalSince1970: 0))
        #expect((italianOwnership?.updatedAt) == Date(timeIntervalSince1970: 0))
        let indexes = try await database.dbWriter.read { db in
            try String.fetchAll(
                db,
                sql: "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'card_ownership'"
            )
        }
        #expect(indexes.contains("card_ownership_updated_at"), Comment(rawValue: "got \(indexes)"))

        // Schema v3: performance indexes only, data untouched (asserted
        // above). Every index the repositories rely on must exist.
        let allIndexes = try await database.dbWriter.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'index'")
        }
        for expected in [
            "card_set_abbreviation_language", "card_set_language_sort",
            "pokemon_card_deck_limit_language", "pokemon_card_set_lang_number"
        ] {
            #expect(allIndexes.contains(expected), Comment(rawValue: "missing \(expected) in \(allIndexes)"))
        }
    }

    @Test
    func test_ownershipSave_stampsUpdatedAt_andPreservesExplicitTimestamp() async throws {
        let database = try AppDatabase.inMemory()
        let before = Date()
        try await database.cardOwnershipRepository.save(
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 2)
        )
        let stamped = try await database.cardOwnershipRepository.ownership(for: "sv10-001_en-US")
        let timestamp = try #require(stamped?.updatedAt)
        // GRDB serializes dates with millisecond precision.
        #expect(timestamp >= (before.addingTimeInterval(-0.001)))
        #expect(timestamp <= (Date().addingTimeInterval(0.001)))

        // Sync applies pass the remote timestamp through: it must not be
        // restamped to now, or applied records would look freshly edited.
        let remoteStamp = Date(timeIntervalSince1970: 1_700_000_000)
        try await database.cardOwnershipRepository.save(
            CardOwnership(variantID: "sv10-001_en-US", copiesCount: 5, updatedAt: remoteStamp)
        )
        let applied = try await database.cardOwnershipRepository.ownership(for: "sv10-001_en-US")
        #expect((applied?.copiesCount) == 5)
        #expect(isApproximatelyEqual(applied?.updatedAt?.timeIntervalSince1970 ?? 0, remoteStamp.timeIntervalSince1970, accuracy: 1))
    }
}
