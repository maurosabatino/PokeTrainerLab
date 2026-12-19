import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

/// Corruption recovery for `AppDatabase.onDisk(at:)`: a provably
/// unreadable database file is quarantined (never deleted) and
/// recreated instead of crashing launch, and the recovery is
/// reported so sync can treat ownership as unavailable. A readable
/// database is never quarantined.
final class AppDatabaseRecoveryTests: XCTestCase {
    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptl-db-recovery-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory
    }

    func test_onDisk_corruptFile_quarantinedAndRecreated() async throws {
        let directory = try makeDirectory()
        let databaseURL = directory.appendingPathComponent("poketrainerlab.sqlite")
        let garbage = Data(repeating: 0xAB, count: 8192)
        try garbage.write(to: databaseURL)

        let database = try AppDatabase.onDisk(at: databaseURL)

        guard case .databaseQuarantined(let files) = database.recovery else {
            return XCTFail("expected databaseQuarantined recovery, got \(String(describing: database.recovery))")
        }
        XCTAssertEqual(files.count, 1)
        let quarantined = try XCTUnwrap(files.first)
        XCTAssertEqual(quarantined.deletingLastPathComponent().lastPathComponent, "Quarantine")
        XCTAssertEqual(try Data(contentsOf: quarantined), garbage, "corrupt bytes are preserved, not deleted")

        // The recreated database is usable and empty.
        let ownerships = try await database.cardOwnershipRepository.ownerships()
        XCTAssertTrue(ownerships.isEmpty)

        // A second open is a normal open with no further quarantine.
        let reopened = try AppDatabase.onDisk(at: databaseURL)
        XCTAssertNil(reopened.recovery)
        let quarantineContents = try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Quarantine").path
        )
        XCTAssertEqual(quarantineContents.count, 1)
    }

    func test_onDisk_createsParentDirectory() async throws {
        let directory = try makeDirectory()
        let databaseURL = directory
            .appendingPathComponent("Nested", isDirectory: true)
            .appendingPathComponent("poketrainerlab.sqlite")

        let database = try AppDatabase.onDisk(at: databaseURL)
        XCTAssertNil(database.recovery)
        XCTAssertTrue(FileManager.default.fileExists(atPath: databaseURL.path))
    }

    func test_onDisk_healthyDatabase_noRecovery_ownershipPreserved() async throws {
        let directory = try makeDirectory()
        let databaseURL = directory.appendingPathComponent("poketrainerlab.sqlite")

        do {
            let database = try AppDatabase.onDisk(at: databaseURL)
            XCTAssertNil(database.recovery)
            try await database.cardOwnershipRepository.save(
                CardOwnership(variantID: "sv10-001_en-US", copiesCount: 3)
            )
        }

        let reopened = try AppDatabase.onDisk(at: databaseURL)
        XCTAssertNil(reopened.recovery)
        let ownership = try await reopened.cardOwnershipRepository.ownership(for: "sv10-001_en-US")
        XCTAssertEqual(ownership?.copiesCount, 3)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: directory.appendingPathComponent("Quarantine").path
            )
        )
    }
}
