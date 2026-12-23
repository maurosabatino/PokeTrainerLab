import CoreTransferable
import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import UniformTypeIdentifiers
import Testing
@testable import PokeTrainerLab

@Suite(.serialized)
final class BackupExportTests {
    @Test
    func testDeckShareProducesCurrentFilesWithTheRightTypeAndName() async throws {
        let deck = Deck(name: "Charizard / ex")
        let csv = DeckFileExporter.CSV(deck: deck, cardsByVariantID: [:])
        let json = DeckFileExporter.JSON(deck: deck, cardsByVariantID: [:], logger: nil)

        #expect((csv.suggestedFilename) == "Charizard-ex.csv")
        #expect((json.suggestedFilename) == "Charizard-ex.json")

        let actualCSV = try await csv.exported(as: .commaSeparatedText)
        let actualJSON = try await json.exported(as: .json)
        let expectedCSV = ExportDeckCSVUseCase().execute(deck: deck, cardsByVariantID: [:])
        let expectedJSON = try ExportDeckJSONUseCase().execute(deck: deck, cardsByVariantID: [:])
        #expect(String(data: actualCSV, encoding: .utf8) == expectedCSV)
        #expect(actualJSON == expectedJSON)
    }

    @Test
    func test_backupEnvelopeRoundTripsDecksAndProfile() throws {
        let deck = Deck(name: "Charizard ex", cards: [])
        let backup = UserDataBackup(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            decks: [deck],
            profile: .default
        )
        let decoded = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup))
        #expect((decoded.version) == (UserDataBackup.currentVersion))
        #expect((decoded.decks) == [deck])
        #expect((decoded.profile) == .default)
        #expect((decoded.deckNotes) == nil)
    }

    @Test
    func test_backupRoundTripsDeckNotes() throws {
        let deck = Deck(name: "Charizard ex")
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let note = DeckNote(deckID: deck.id, body: "Prioritize the setup.", updatedAt: timestamp)
        let backup = UserDataBackup(exportedAt: timestamp, decks: [deck], profile: .default, deckNotes: [note])

        let restored = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup))

        #expect((restored.deckNotes) == [note])
    }

    @Test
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

        #expect((restored.ownership) == ownership)
        #expect((restored.competition) == archive)
    }

    @Test
    func test_legacyBackupCanStillBeRead() throws {
        let backup = UserDataBackup(exportedAt: .distantPast, decks: [], profile: .default)
        let encoded = try BackupSerializer.backupJSON(backup)
        var legacy = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy["version"] = 1

        let restored = try BackupSerializer.decodeBackup(JSONSerialization.data(withJSONObject: legacy))

        #expect((restored.ownership) == nil)
        #expect((restored.competition) == nil)
        #expect((restored.profile) == .default)
    }

    @MainActor
    @Test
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

        #expect((model.errorMessage) == nil)
        let restored = try await matches.matches()
        #expect(restored == [match])
        let ownership = try await database.cardOwnershipRepository.ownerships()
        #expect(Set(ownership) == [previous, imported])
    }

    @Test
    func test_decodeBackupRejectsUnsupportedVersion() throws {
        let json = """
        {"version":99,"exportedAt":"2026-12-15T00:00:00Z","decks":[],"profile":\
        {"cardLanguage":{"identifier":"it-IT"},"appLanguage":"it","competitiveFormat":"standard"}}
        """
        #expect(throws: (any Error).self) { _ = try BackupSerializer.decodeBackup(Data(json.utf8)) }
    }

    @Test
    func test_csvFieldEscaping() {
        #expect((BackupSerializer.escapeCSVField("Pikachu")) == "Pikachu")
        #expect((BackupSerializer.escapeCSVField("a,b")) == "\"a,b\"")
        #expect((BackupSerializer.escapeCSVField("say \"hi\"")) == "\"say \"\"hi\"\"\"")
        // A carriage return must be quoted too, or the importer reads it
        // as a record break on re-import.
        #expect((BackupSerializer.escapeCSVField("a\rb")) == "\"a\rb\"")
        #expect((BackupSerializer.escapeCSVField("a\nb")) == "\"a\nb\"")
        // Formula injection: spreadsheet-evaluated prefixes are
        // neutralised with the text marker, even after leading space.
        #expect((BackupSerializer.escapeCSVField("=2+5")) == "'=2+5")
        #expect((BackupSerializer.escapeCSVField("  @SUM(A1)")) == "'  @SUM(A1)")
        #expect((BackupSerializer.escapeCSVField("-Pikachu")) == "'-Pikachu")
    }

    /// Deterministic mutations of a valid backup: decode either throws
    /// or returns a backup satisfying the same invariants restore
    /// relies on (unique IDs, non-negative ownership). Fixed seed, so
    /// a failure reproduces exactly.
    @Test
    func test_fuzz_decodeBackup_neverCrashesAndAcceptedBackupsStayValid() throws {
        let deck = Deck(name: "Charizard ex")
        let backup = UserDataBackup(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            decks: [deck],
            profile: .default,
            ownership: [CardOwnership(variantID: "sv10-001_en-US", copiesCount: 2)]
        )
        let original = [UInt8](try BackupSerializer.backupJSON(backup))
        let alphabet: [UInt8] = [UInt8]("\"{}[]:,.0123456789-truefalsn".utf8)
        for index in 0 ..< 300 {
            var rng = SeededRandomNumberGenerator(seed: 0xBACC &+ UInt64(index))
            var bytes = original
            for _ in 0 ..< (1 + Int(rng.next() % 6)) where !bytes.isEmpty {
                let position = Int(rng.next() % UInt64(bytes.count))
                switch rng.next() % 4 {
                case 0: bytes[position] = alphabet[Int(rng.next() % UInt64(alphabet.count))]
                case 1: bytes.remove(at: position)
                case 2: bytes.insert(alphabet[Int(rng.next() % UInt64(alphabet.count))], at: position)
                default: bytes = Array(bytes.prefix(position))
                }
            }
            guard let decoded = try? BackupSerializer.decodeBackup(Data(bytes)) else { continue }
            #expect((Set(decoded.decks.map(\.id)).count) == (decoded.decks.count), Comment(rawValue: "seed \(index)"))
            for ownership in decoded.ownership ?? [] {
                #expect((ownership.copiesCount) >= 0, Comment(rawValue: "seed \(index)"))
                #expect(!(ownership.variantID.isEmpty), Comment(rawValue: "seed \(index)"))
            }
        }
    }

    @Test
    func test_decodeBackupRejectsOversizedAndDuplicateDeckIDs() throws {
        let oversized = Data(count: BackupSerializer.maxBackupBytes + 1)
        #expect(throws: (any Error).self) { _ = try BackupSerializer.decodeBackup(oversized) }

        let deck = Deck(name: "Duplicated")
        let backup = UserDataBackup(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            decks: [deck, deck],
            profile: .default
        )
        #expect(throws: (any Error).self) { _ = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup)) }
    }

    @Test
    func test_decodeBackupRejectsImplausibleQuantities() throws {
        let deck = Deck(name: "Hostile", cards: [
            DeckCard(
                variantID: "v", functionalCardID: "f", deckLimitID: "d",
                section: .energy, quantity: Int.max
            )
        ])
        let backup = UserDataBackup(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            decks: [deck], profile: .default,
            ownership: [CardOwnership(variantID: "v", copiesCount: Int.max)]
        )
        #expect(throws: (any Error).self) { _ = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup)) }
    }

    @Test
    func test_collectionCSVSkipsOwnershipsMissingFromCatalog() {
        let result = BackupSerializer.collectionCSV(
            cards: [],
            ownerships: [CardOwnership(variantID: "sv01-001", copiesCount: 2)]
        )
        #expect((result.skipped) == 1)
        #expect(result.csv.hasPrefix("Type,Locale,Id,Number,Name,Variant,Quantity"))
    }
}

private struct BackupProfile: UserProfileRepository {
    func load() -> UserProfile { .default }
    func save(_ profile: UserProfile) {}
}

extension BackupExportTests {
    @Test
    func test_decodeBackupRejectsUnresolvedQuantityAndDuplicateDeckCardIDs() throws {
        func backup(deck: Deck) -> UserDataBackup {
            UserDataBackup(
                exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
                decks: [deck], profile: .default
            )
        }
        for quantity in [Int.max, 0, -1, 101] {
            let deck = Deck(name: "Hostile", unresolvedImportLines: [
                DeckImportLine(
                    quantity: quantity, name: "Evil", setCode: "SVE",
                    collectorNumber: "1", section: .energy
                )
            ])
            #expect(throws: (any Error).self, Comment(rawValue: "quantity \(quantity)")) { _ = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup(deck: deck))) }
        }
        let sharedID = UUID()
        func row(_ variantID: String) -> DeckCard {
            DeckCard(
                id: sharedID, variantID: variantID, functionalCardID: "f",
                deckLimitID: variantID, section: .pokemon, quantity: 1
            )
        }
        let duplicated = Deck(name: "Duplicated", cards: [row("a"), row("b")])
        #expect(throws: (any Error).self) { _ = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup(deck: duplicated))) }

        let valid = Deck(name: "Valid", unresolvedImportLines: [
            DeckImportLine(
                quantity: 60, name: "Basic Energy", setCode: "SVE",
                collectorNumber: "1", section: .energy
            )
        ])
        #expect(throws: Never.self) { _ = try BackupSerializer.decodeBackup(BackupSerializer.backupJSON(backup(deck: valid))) }
    }
}
