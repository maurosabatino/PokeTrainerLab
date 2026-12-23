import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

/// Corruption recovery for `AppDatabase.onDisk(at:)`: a provably
/// unreadable database file is quarantined (never deleted) and
/// recreated instead of crashing launch, and the recovery is
/// reported so sync can treat ownership as unavailable. A readable
/// database is never quarantined.
@Suite(.serialized)
final class AppDatabaseRecoveryTests {
    private var cleanupDirectories: [URL] = []

    deinit {
        for directory in cleanupDirectories {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptl-db-recovery-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cleanupDirectories.append(directory)
        return directory
    }

    @Test
    func test_onDisk_corruptFile_quarantinedAndRecreated() async throws {
        let directory = try makeDirectory()
        let databaseURL = directory.appendingPathComponent("poketrainerlab.sqlite")
        let garbage = Data(repeating: 0xAB, count: 8192)
        try garbage.write(to: databaseURL)

        let database = try AppDatabase.onDisk(at: databaseURL)

        guard case .databaseQuarantined(let files) = database.recovery else {
            Issue.record(Comment(rawValue: "expected databaseQuarantined recovery, got \(String(describing: database.recovery))"))
            return
        }
        #expect((files.count) == 1)
        let quarantined = try #require(files.first)
        #expect((quarantined.deletingLastPathComponent().lastPathComponent) == "Quarantine")
        #expect((try Data(contentsOf: quarantined)) == garbage, Comment(rawValue: "corrupt bytes are preserved, not deleted"))

        // The recreated database is usable and empty.
        let ownerships = try await database.cardOwnershipRepository.ownerships()
        #expect(ownerships.isEmpty)

        // A second open is a normal open with no further quarantine.
        let reopened = try AppDatabase.onDisk(at: databaseURL)
        #expect((reopened.recovery) == nil)
        let quarantineContents = try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Quarantine").path
        )
        #expect((quarantineContents.count) == 1)
    }

    @Test
    func test_onDisk_createsParentDirectory() async throws {
        let directory = try makeDirectory()
        let databaseURL = directory
            .appendingPathComponent("Nested", isDirectory: true)
            .appendingPathComponent("poketrainerlab.sqlite")

        let database = try AppDatabase.onDisk(at: databaseURL)
        #expect((database.recovery) == nil)
        #expect(FileManager.default.fileExists(atPath: databaseURL.path))
    }

    @Test
    func test_onDisk_healthyDatabase_noRecovery_ownershipPreserved() async throws {
        let directory = try makeDirectory()
        let databaseURL = directory.appendingPathComponent("poketrainerlab.sqlite")

        do {
            let database = try AppDatabase.onDisk(at: databaseURL)
            #expect((database.recovery) == nil)
            try await database.cardOwnershipRepository.save(
                CardOwnership(variantID: "sv10-001_en-US", copiesCount: 3)
            )
        }

        let reopened = try AppDatabase.onDisk(at: databaseURL)
        #expect((reopened.recovery) == nil)
        let ownership = try await reopened.cardOwnershipRepository.ownership(for: "sv10-001_en-US")
        #expect((ownership?.copiesCount) == 3)
        #expect(!(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("Quarantine").path
        )))
    }
}
