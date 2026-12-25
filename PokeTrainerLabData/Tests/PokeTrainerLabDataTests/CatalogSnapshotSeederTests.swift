import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class CatalogSnapshotSeederTests {
    private func counts(_ database: AppDatabase) async throws -> [Int] {
        try await database.dbWriter.read { db in
            try ["series", "card_set", "pokemon_card", "card_ownership", "card_pricing"].map { table in
                try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table)") ?? -1
            }
        }
    }

    @Test
    func testRealColdSeedAndSecondInvocationPreserveCounts() async throws {
        let database = try AppDatabase.inMemory()
        let start = ContinuousClock.now
        let result = try await CatalogSnapshotSeeder.seedBundledIfEmpty(in: database)
        print("Actual bundled catalog seed duration: \(start.duration(to: .now))")
        let reader = try CatalogSnapshotReader.bundled()
        let quarantine = reader.manifest.shards.filter { $0.coverage == "orphanSetMetadata" }.reduce(0) { $0 + $1.cardCount }
        #expect(result == .seeded(series: reader.manifest.series.count, sets: reader.manifest.setCount,
                                  cards: reader.manifest.cardCount - quarantine, quarantinedCards: quarantine))
        let first = try await counts(database)
        #expect(first == [reader.manifest.series.count, reader.manifest.setCount, reader.manifest.cardCount - quarantine, 0, 0])
        let italianReady = try await CatalogSnapshotSeeder.hasLocalCatalog(in: database, language: CardLanguage(identifier: "it-IT"))
        let japaneseReady = try await CatalogSnapshotSeeder.hasLocalCatalog(in: database, language: CardLanguage(identifier: "ja-JP"))
        #expect(italianReady); #expect(japaneseReady)
        let second = try await CatalogSnapshotSeeder.seedBundledIfEmpty(in: database)
        #expect(second == .skippedExisting)
        let secondCounts = try await counts(database)
        #expect(secondCounts == first)
        let orphanCount = try await database.dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT count(*) FROM pokemon_card WHERE set_code = 'ex7'")
        }
        let ex7Expected = reader.manifest.shards.first { $0.language == "it-IT" && $0.setCode == "ex7" }
        #expect(orphanCount == (ex7Expected?.coverage == "orphanSetMetadata" ? 0 : ex7Expected?.cardCount))
        let card = try await database.cardRepository.card(id: "me06-001_it-IT", language: CardLanguage(identifier: "it-IT"))
        #expect(card != nil)
    }

    @Test
    func testWarmPartialCatalogAndUserOwnershipAreNotChanged() async throws {
        let database = try AppDatabase.inMemory()
        // A single catalog row is enough to prevent seeding; no overwrite of
        // existing partial or newer catalogue. Ownership is independent.
        try await database.dbWriter.write { db in
            try SeriesRecord(id: "existing", name: "Preserve me", numberOfSet: 7, sortOrder: 1).insert(db)
            try CardOwnershipRecord(variantID: "owned-fixture", copiesCount: 3, updatedAt: Date(timeIntervalSince1970: 123)).insert(db)
        }
        let old = try await counts(database)
        let result = try await CatalogSnapshotSeeder.seedBundledIfEmpty(in: database)
        #expect(result == .skippedExisting)
        let later = try await counts(database)
        #expect(old == later)
        let preserved = try await database.dbWriter.read { db in
            (try SeriesRecord.fetchOne(db, key: "existing")?.name, try CardOwnershipRecord.fetchOne(db, key: "owned-fixture")?.copiesCount)
        }
        #expect((preserved.0) == "Preserve me")
        #expect((preserved.1) == 3)
    }

    @Test
    func testVersionedAdditiveBaselineRepairsPartialCatalogAndPreservesOwnership() async throws {
        let db = try AppDatabase.inMemory()
        try await db.dbWriter.write { writer in
            try SeriesRecord(id: "local", name: "Local existing", numberOfSet: 0, sortOrder: 0).insert(writer)
            try CardOwnershipRecord(variantID: "owned-fixture", copiesCount: 8, updatedAt: Date(timeIntervalSince1970: 123)).insert(writer)
        }
        let revision = try CatalogSnapshotReader.bundledRevision()
        let result = try await CatalogSnapshotSeeder.refreshBundledIfNeeded(in: db)
        guard case let .merged(actual, _, _, added, quarantine) = result else {
            Issue.record("Expected merged baseline"); return
        }
        #expect(actual == revision)
        #expect(added > 50_000)
        #expect(quarantine == 0)
        let ex7 = try await db.cardRepository.card(id: "ex7-100_it-IT", language: .italian)
        #expect(ex7.setCode == "ex7")
        #expect(try await db.cardOwnershipRepository.ownership(for: "owned-fixture")?.copiesCount == 8)
        let count = try await counts(db)
        #expect(try await CatalogSnapshotSeeder.refreshBundledIfNeeded(in: db) == .unchanged(revision: revision))
        #expect(try await counts(db) == count)
    }

    @Test
    func testLateTamperedShardRollsBackEarlierWrites() async throws {
        let bundled = try CatalogSnapshotReader.bundled()
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let shards = Array(bundled.manifest.shards.filter { $0.coverage == "atLeastExpected" && $0.cardCount > 0 }.prefix(2))
        #expect((shards.count) == 2)
        try manager.copyItem(at: bundled.root.appendingPathComponent(bundled.manifest.series.path), to: root.appendingPathComponent(bundled.manifest.series.path))
        for shard in shards {
            let destination = root.appendingPathComponent(shard.path)
            try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try manager.copyItem(at: bundled.root.appendingPathComponent(shard.path), to: destination)
        }
        // Match file count and manifest aggregates, then corrupt the *last*
        // shard. First shard + series are inserted inside staging transaction.
        let manifest = CatalogSnapshotReader.Manifest(schemaVersion: bundled.manifest.schemaVersion, kind: "scopedSnapshot", source: "fixture subset", completeGlobalCatalog: false, languages: bundled.manifest.languages, series: bundled.manifest.series,
                                                      shards: shards, setCount: shards.count, cardCount: shards.reduce(0) { $0 + $1.cardCount }, coverage: ["atLeastExpected": shards.count])
        try JSONEncoder().encode(manifest).write(to: root.appendingPathComponent("snapshot-manifest-v1.json"))
        let corrupt = root.appendingPathComponent(shards[1].path)
        var bytes = try Data(contentsOf: corrupt)
        bytes.append(0x20)
        try bytes.write(to: corrupt)
        let reader = try CatalogSnapshotReader(root: root)
        let database = try AppDatabase.inMemory()
        do {
            _ = try await reader.seedIfEmpty(in: database)
            Issue.record(Comment(rawValue: "Expected hash/size failure"))
        } catch { #expect(String(describing: error).contains("snapshot file size")) }
        let remaining = try await counts(database)
        #expect(remaining == [0, 0, 0, 0, 0])
    }
}
