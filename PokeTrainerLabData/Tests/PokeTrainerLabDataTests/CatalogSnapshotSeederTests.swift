import Foundation
import GRDB
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class CatalogSnapshotSeederTests: XCTestCase {
    private func counts(_ database: AppDatabase) async throws -> [Int] {
        try await database.dbWriter.read { db in
            try ["series", "card_set", "pokemon_card", "card_ownership", "card_pricing"].map { table in
                try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table)") ?? -1
            }
        }
    }

    func testRealColdSeedAndSecondInvocationPreserveCounts() async throws {
        let database = try AppDatabase.inMemory()
        let start = ContinuousClock.now
        let result = try await CatalogSnapshotSeeder.seedBundledIfEmpty(in: database)
        print("Actual bundled catalog seed duration: \(start.duration(to: .now))")
        let reader = try CatalogSnapshotReader.bundled()
        let quarantine = reader.manifest.shards.filter { $0.coverage == "orphanSetMetadata" }.reduce(0) { $0 + $1.cardCount }
        XCTAssertEqual(result, .seeded(series: reader.manifest.series.count, sets: reader.manifest.setCount,
                                       cards: reader.manifest.cardCount - quarantine, quarantinedCards: quarantine))
        let first = try await counts(database)
        XCTAssertEqual(first, [reader.manifest.series.count, reader.manifest.setCount, reader.manifest.cardCount - quarantine, 0, 0])
        let italianReady = try await CatalogSnapshotSeeder.hasLocalCatalog(in: database, language: CardLanguage(identifier: "it-IT"))
        let japaneseReady = try await CatalogSnapshotSeeder.hasLocalCatalog(in: database, language: CardLanguage(identifier: "ja-JP"))
        XCTAssertTrue(italianReady); XCTAssertTrue(japaneseReady)
        let second = try await CatalogSnapshotSeeder.seedBundledIfEmpty(in: database)
        XCTAssertEqual(second, .skippedExisting)
        let secondCounts = try await counts(database)
        XCTAssertEqual(secondCounts, first)
        let orphanCount = try await database.dbWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT count(*) FROM pokemon_card WHERE set_code = 'ex7'")
        }
        XCTAssertEqual(orphanCount, 0)
        let card = try await database.cardRepository.card(id: "me06-001_it-IT", language: CardLanguage(identifier: "it-IT"))
        XCTAssertNotNil(card)
    }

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
        XCTAssertEqual(result, .skippedExisting)
        let later = try await counts(database)
        XCTAssertEqual(old, later)
        let preserved = try await database.dbWriter.read { db in
            (try SeriesRecord.fetchOne(db, key: "existing")?.name, try CardOwnershipRecord.fetchOne(db, key: "owned-fixture")?.copiesCount)
        }
        XCTAssertEqual(preserved.0, "Preserve me")
        XCTAssertEqual(preserved.1, 3)
    }

    func testLateTamperedShardRollsBackEarlierWrites() async throws {
        let bundled = try CatalogSnapshotReader.bundled()
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let shards = Array(bundled.manifest.shards.filter { $0.coverage == "atLeastExpected" && $0.cardCount > 0 }.prefix(2))
        XCTAssertEqual(shards.count, 2)
        try manager.copyItem(at: bundled.root.appendingPathComponent(bundled.manifest.series.path), to: root.appendingPathComponent(bundled.manifest.series.path))
        for shard in shards {
            try manager.copyItem(at: bundled.root.appendingPathComponent(shard.path), to: root.appendingPathComponent(shard.path))
        }
        // Match file count and manifest aggregates, then corrupt the *last*
        // shard. First shard + series are inserted inside staging transaction.
        let manifest = CatalogSnapshotReader.Manifest(schemaVersion: 1, kind: "scopedSnapshot", source: "fixture subset", completeGlobalCatalog: false, languages: bundled.manifest.languages, series: bundled.manifest.series,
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
            XCTFail("Expected hash/size failure")
        } catch { XCTAssertTrue(String(describing: error).contains("snapshot file size")) }
        let remaining = try await counts(database)
        XCTAssertEqual(remaining, [0, 0, 0, 0, 0])
    }
}
