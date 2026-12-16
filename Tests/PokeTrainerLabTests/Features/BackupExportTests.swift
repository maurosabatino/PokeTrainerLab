import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLab

final class BackupExportTests: XCTestCase {
    func test_backupEnvelopeRoundTripsDecksAndProfile() throws {
        let deck = Deck(name: "Charizard ex", cards: [])
        let backup = UserDataBackup(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            decks: [deck],
            profile: .default
        )
        let decoded = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup))
        XCTAssertEqual(decoded.version, UserDataBackup.currentVersion)
        XCTAssertEqual(decoded.decks, [deck])
        XCTAssertEqual(decoded.profile, .default)
        XCTAssertNil(decoded.deckNotes)
    }

    func test_backupRoundTripsDeckNotes() throws {
        let deck = Deck(name: "Charizard ex")
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let note = DeckNote(deckID: deck.id, body: "Prioritize the setup.", updatedAt: timestamp)
        let backup = UserDataBackup(exportedAt: timestamp, decks: [deck], profile: .default, deckNotes: [note])

        let restored = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup))

        XCTAssertEqual(restored.deckNotes, [note])
    }

    func test_backupIncludesOwnershipAndCompetitionWithBattleLog() throws {
        let deck = Deck(name: "Charizard ex")
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        let opponent = DeckArchetype(name: "Dragapult")
        let match = MatchRecord(deckID: deck.id, opponentArchetype: opponent, outcome: .tie, playedAt: when, battleLog: "Log")
        let assessment = MatchupEntry(deckID: deck.id, opponentArchetype: opponent, assessment: .even, updatedAt: when)
        let ownership = [CardOwnership(variantID: "variant", copiesCount: 2)]
        let archive = CompetitionBackup(matches: [match], assessments: [assessment])
        let backup = UserDataBackup(
            exportedAt: when, decks: [deck], profile: .default, ownership: ownership, competition: archive
        )

        let restored = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup))

        XCTAssertEqual(restored.ownership, ownership)
        XCTAssertEqual(restored.competition, archive)
    }

    func test_legacyBackupCanStillBeRead() throws {
        let backup = UserDataBackup(exportedAt: .distantPast, decks: [], profile: .default)
        let encoded = try BackupSerializer.backupJSON(backup)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy["version"] = 1

        let restored = try BackupSerializer.decodeBackup(JSONSerialization.data(withJSONObject: legacy))

        XCTAssertNil(restored.ownership)
        XCTAssertNil(restored.competition)
        XCTAssertEqual(restored.profile, .default)
    }

    @MainActor
    func test_restoreMergesOwnershipAndCompetitionWithoutDuplicatingMatches() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let database = try AppDatabase.inMemory()
        let decks = FileDeckRepository(fileURL: directory.appendingPathComponent("decks.json"))
        let matches = FileMatchRepository(fileURL: directory.appendingPathComponent("competition.json"))
        let model = BackupExportViewModel(
            cardRepository: database.cardRepository, cardOwnershipRepository: database.cardOwnershipRepository,
            deckRepository: decks, userProfileRepository: BackupProfile(), deckNoteRepository: decks,
            competitionRepository: matches
        )
        let deck = Deck(name: "Restored")
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        let opponent = DeckArchetype(name: "Dragapult")
        let match = MatchRecord(deckID: deck.id, opponentArchetype: opponent, outcome: .tie, playedAt: when, battleLog: "Log")
        let previous = CardOwnership(variantID: "previous", copiesCount: 1)
        let imported = CardOwnership(variantID: "imported", copiesCount: 2)
        try await database.cardOwnershipRepository.save(previous)
        let backup = UserDataBackup(
            exportedAt: when, decks: [deck], profile: .default, ownership: [imported],
            competition: CompetitionBackup(matches: [match], assessments: [])
        )
        let url = directory.appendingPathComponent("backup.json")
        try BackupSerializer.backupJSON(backup).write(to: url)

        await model.restoreBackup(from: url)
        await model.restoreBackup(from: url)

        XCTAssertNil(model.errorMessage)
        let restored = try await matches.matches()
        XCTAssertEqual(restored, [match])
        let ownership = try await database.cardOwnershipRepository.ownerships()
        XCTAssertEqual(Set(ownership), [previous, imported])
    }

    func test_decodeBackupRejectsUnsupportedVersion() throws {
        let json = """
        {"version":99,"exportedAt":"2026-12-15T00:00:00Z","decks":[],"profile":\
        {"cardLanguage":{"identifier":"it-IT"},"appLanguage":"it","competitiveFormat":"standard"}}
        """
        XCTAssertThrowsError(try BackupSerializer.decodeBackup(Data(json.utf8)))
    }

    func test_csvFieldEscaping() {
        XCTAssertEqual(BackupSerializer.escapeCSVField("Pikachu"), "Pikachu")
        XCTAssertEqual(BackupSerializer.escapeCSVField("a,b"), "\"a,b\"")
        XCTAssertEqual(BackupSerializer.escapeCSVField("say \"hi\""), "\"say \"\"hi\"\"\"")
    }

    func test_collectionCSVSkipsOwnershipsMissingFromCatalog() {
        let result = BackupSerializer.collectionCSV(
            cards: [],
            ownerships: [CardOwnership(variantID: "sv01-001", copiesCount: 2)]
        )
        XCTAssertEqual(result.skipped, 1)
        XCTAssertTrue(result.csv.hasPrefix("Type,Locale,Id,Number,Name,Variant,Quantity"))
    }
}

private struct BackupProfile: UserProfileRepository {
    func load() -> UserProfile { .default }
    func save(_ profile: UserProfile) {}
}
