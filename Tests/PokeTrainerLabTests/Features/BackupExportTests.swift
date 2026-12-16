import Foundation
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
