import Foundation
import GRDB
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

/// Corruption recovery for the two user-data JSON archives (decks,
/// competition) and the pre-migration database backup. The contract
/// under test: never a silent empty archive, never a permanently
/// bricked one, corrupt bytes quarantined rather than deleted, and a
/// future-version file left exactly as found.
@Suite(.serialized)
final class JSONArchiveRecoveryTests {
    private var cleanupDirectories: [URL] = []

    deinit {
        for directory in cleanupDirectories {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ptl-archive-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cleanupDirectories.append(directory)
        return directory
    }

    private func quarantineFiles(in directory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.contains(".corrupt-") }
            .sorted()
    }

    // MARK: - Decks archive

    @Test
    func test_decks_corruptPrimary_recoversFromBackupAndQuarantines() async throws {
        let directory = try makeDirectory()
        let file = directory.appendingPathComponent("decks.json")
        let repository = FileDeckRepository(fileURL: file)
        let deck = Deck(name: "Gardevoir ex")
        try await repository.save(deck)
        #expect(FileManager.default.fileExists(atPath: file.path + ".bak"))

        try Data("{\"version\":1,\"decks\":[".utf8).write(to: file)

        let reopened = FileDeckRepository(fileURL: file)
        let decks = try await reopened.decks()
        #expect((decks.map(\.id)) == [deck.id])
        #expect((try quarantineFiles(in: directory).count) == 1)
        // Primary was restored from the backup: a second load is normal
        // and does not quarantine anything else.
        let again = try await reopened.decks()
        #expect((again.map(\.id)) == [deck.id])
        #expect((try quarantineFiles(in: directory).count) == 1)
    }

    @Test
    func test_decks_corruptPrimaryAndBackup_throwsOnceThenStartsEmpty() async throws {
        let directory = try makeDirectory()
        let file = directory.appendingPathComponent("decks.json")
        let repository = FileDeckRepository(fileURL: file)
        try await repository.save(Deck(name: "Lost"))
        try Data("not json".utf8).write(to: file)
        try Data("also not json".utf8).write(to: URL(fileURLWithPath: file.path + ".bak"))

        do {
            _ = try await repository.decks()
            Issue.record(Comment(rawValue: "corrupt primary and backup must not read as an empty archive"))
        } catch JSONArchiveError.unrecoverableArchive(let quarantined) {
            #expect((quarantined.count) == 2)
        }
        #expect((try quarantineFiles(in: directory).count) == 2)

        // Loud once, not bricked forever: the next load starts empty and
        // saving works again, with the corrupt bytes still quarantined.
        let decks = try await repository.decks()
        #expect(decks.isEmpty)
        try await repository.save(Deck(name: "Fresh"))
        let saved = try await repository.decks()
        #expect((saved.map(\.name)) == ["Fresh"])
        #expect((try quarantineFiles(in: directory).count) == 2)
    }

    @Test
    func test_decks_missingPrimary_recoversFromBackup() async throws {
        let directory = try makeDirectory()
        let file = directory.appendingPathComponent("decks.json")
        let repository = FileDeckRepository(fileURL: file)
        let deck = Deck(name: "Survivor")
        try await repository.save(deck)
        try FileManager.default.removeItem(at: file)

        let decks = try await repository.decks()
        #expect((decks.map(\.id)) == [deck.id])
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test
    func test_decks_futureVersion_leftUntouched() async throws {
        let directory = try makeDirectory()
        let file = directory.appendingPathComponent("decks.json")
        let future = #"{"version":99,"updatedAt":"2026-01-01T00:00:00Z","decks":[]}"#
        try Data(future.utf8).write(to: file)
        let repository = FileDeckRepository(fileURL: file)

        do {
            _ = try await repository.decks()
            Issue.record(Comment(rawValue: "future version must throw"))
        } catch FileDeckRepositoryError.unsupportedVersion(let version) {
            #expect(version == 99)
        }
        // Not quarantined, not overwritten, no backup invented.
        #expect((try String(contentsOf: file, encoding: .utf8)) == future)
        #expect(try quarantineFiles(in: directory).isEmpty)
        #expect(!(FileManager.default.fileExists(atPath: file.path + ".bak")))
    }

    // MARK: - Competition archive

    @Test
    func test_competition_corruptPrimary_recoversMatchesFromBackup() async throws {
        let directory = try makeDirectory()
        let file = directory.appendingPathComponent("competition.json")
        let repository = FileMatchRepository(fileURL: file)
        let match = MatchRecord(
            deckID: UUID(),
            opponentArchetype: DeckArchetype(name: "Dragapult"),
            outcome: .win,
            playedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        try await repository.save(match)
        try Data("{\"version\":1,\"matches\":[".utf8).write(to: file)

        let reopened = FileMatchRepository(fileURL: file)
        let matches = try await reopened.matches()
        #expect((matches.map(\.id)) == [match.id])
        #expect((try quarantineFiles(in: directory).count) == 1)
    }

    @Test
    func test_competition_truncatedToZeroBytes_recoversFromBackup() async throws {
        let directory = try makeDirectory()
        let file = directory.appendingPathComponent("competition.json")
        let repository = FileMatchRepository(fileURL: file)
        let match = MatchRecord(
            deckID: UUID(),
            opponentArchetype: DeckArchetype(name: "Charizard"),
            outcome: .loss,
            playedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        try await repository.save(match)
        try Data().write(to: file)

        let matches = try await repository.matches()
        #expect((matches.map(\.id)) == [match.id])
    }

    // MARK: - Pre-migration database backup

    @Test
    func test_preMigrationBackup_takenOnlyWhenMigrationPending() throws {
        let directory = try makeDirectory()
        let databaseURL = directory.appendingPathComponent("poketrainerlab.sqlite")

        // Fresh install: nothing to protect.
        #expect((try DatabasePreMigrationBackup.backUpIfMigrationPending(databaseURL: databaseURL)) == nil)

        // Schema v1 database: v2/v3 pending, backup must be taken and
        // must itself open as a valid v1 database.
        do {
            let queue = try DatabaseQueue(path: databaseURL.path)
            try AppDatabase.migrator.migrate(queue, upTo: "v1")
            try queue.write { db in
                try db.execute(
                    sql: "INSERT INTO card_ownership (variant_id, copies_count) VALUES (?, ?)",
                    arguments: ["sv10-001_en-US", 3]
                )
            }
        }
        let backup = try #require(try DatabasePreMigrationBackup.backUpIfMigrationPending(databaseURL: databaseURL))
        #expect(backup.lastPathComponent.hasPrefix("pre-migration-v1-to-v3-"))
        let backupQueue = try DatabaseQueue(path: backup.path)
        let copies = try backupQueue.read { db in
            try Int.fetchOne(db, sql: "SELECT copies_count FROM card_ownership WHERE variant_id = 'sv10-001_en-US'")
        }
        #expect(copies == 3)

        // After migrating to current, no further backup is taken.
        _ = try AppDatabase.onDisk(at: databaseURL)
        #expect((try DatabasePreMigrationBackup.backUpIfMigrationPending(databaseURL: databaseURL)) == nil)
    }

    @Test
    func test_preMigrationBackup_rotationKeepsNewestThree() throws {
        let directory = try makeDirectory()
        let databaseURL = directory.appendingPathComponent("poketrainerlab.sqlite")
        let queue = try DatabaseQueue(path: databaseURL.path)
        try AppDatabase.migrator.migrate(queue, upTo: "v1")

        // Distinct timestamps keep filenames unique across the five runs.
        for offset in 0 ..< 5 {
            let now = Date(timeIntervalSince1970: 1_700_000_000 + TimeInterval(offset * 60))
            _ = try DatabasePreMigrationBackup.backUpIfMigrationPending(
                databaseURL: databaseURL, now: now
            )
        }
        let backups = try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Backups").path
        )
        #expect((backups.count) == (DatabasePreMigrationBackup.maxRetainedBackups))
    }
}
