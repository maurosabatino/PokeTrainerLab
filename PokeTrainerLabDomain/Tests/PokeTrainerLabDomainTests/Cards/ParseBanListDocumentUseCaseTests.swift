import XCTest
@testable import PokeTrainerLabDomain

final class ParseBanListDocumentUseCaseTests: XCTestCase {
    private let useCase = ParseBanListDocumentUseCase()

    private func parse(_ json: String) throws -> BanListDocument {
        try useCase.execute(data: Data(json.utf8))
    }

    private func assertThrows(_ json: String, _ expected: BanListImportError) {
        XCTAssertThrowsError(try parse(json)) { error in
            XCTAssertEqual(error as? BanListImportError, expected)
        }
    }

    func test_validDocument_parsesPerFormatEntries() throws {
        let document = try parse("""
        {
          "schemaVersion": 1,
          "source": "Official banned card list, transcribed by hand",
          "updatedAt": "2026-12-17",
          "standard": [],
          "expanded": [
            {"cardName": "Example Card", "setAbbreviation": "ros"},
            {"cardName": "Other Card", "deckLimitID": "other-card-id"}
          ]
        }
        """)
        XCTAssertEqual(document.schemaVersion, 1)
        XCTAssertEqual(document.updatedAt, "2026-12-17")
        XCTAssertTrue(document.standard.isEmpty)
        XCTAssertEqual(document.expanded.count, 2)
        // Abbreviations are normalised to the uppercase form cards carry.
        XCTAssertEqual(document.expanded.first?.setAbbreviation, "ROS")
        XCTAssertEqual(document.totalEntryCount, 2)
    }

    func test_minimalDocument_defaultsOptionalFields() throws {
        let document = try parse("""
        {"schemaVersion": 1, "expanded": [{"cardName": "Example Card"}]}
        """)
        XCTAssertNil(document.source)
        XCTAssertNil(document.updatedAt)
        XCTAssertEqual(document.banLists.expanded.entries.count, 1)
        XCTAssertTrue(document.banLists.standard.entries.isEmpty)
        XCTAssertTrue(document.banLists.banList(for: .unlimited).entries.isEmpty)
    }

    func test_emptyAndInvalidJSON_rejected() {
        XCTAssertThrowsError(try useCase.execute(data: Data())) { error in
            XCTAssertEqual(error as? BanListImportError, .emptyFile)
        }
        assertThrows("not json", .invalidJSON)
        assertThrows("[1, 2]", .rootNotObject)
    }

    func test_schemaVersion_missingWrongTypeAndUnsupported_rejected() {
        assertThrows("{}", .missingField("schemaVersion"))
        assertThrows(
            #"{"schemaVersion": "1", "expanded": [{"cardName": "X"}]}"#,
            .invalidFieldType(field: "schemaVersion")
        )
        assertThrows(
            #"{"schemaVersion": true, "expanded": [{"cardName": "X"}]}"#,
            .invalidFieldType(field: "schemaVersion")
        )
        assertThrows(
            #"{"schemaVersion": 2, "expanded": [{"cardName": "X"}]}"#,
            .unsupportedSchemaVersion(2)
        )
    }

    func test_unknownFields_rejectedAtRootAndEntry() {
        assertThrows(
            #"{"schemaVersion": 1, "bans": []}"#,
            .unknownField("bans")
        )
        assertThrows(
            #"{"schemaVersion": 1, "expanded": [{"cardName": "X", "number": 77}]}"#,
            .invalidEntry(format: "expanded", index: 0, reason: .unknownField("number"))
        )
    }

    func test_invalidEntries_reportFormatIndexAndReason() {
        assertThrows(
            #"{"schemaVersion": 1, "standard": [{"setAbbreviation": "ROS"}]}"#,
            .invalidEntry(format: "standard", index: 0, reason: .missingCardName)
        )
        assertThrows(
            #"{"schemaVersion": 1, "expanded": [{"cardName": "  "}]}"#,
            .invalidEntry(format: "expanded", index: 0, reason: .emptyCardName)
        )
        assertThrows(
            #"{"schemaVersion": 1, "expanded": [{"cardName": "X", "setAbbreviation": "R S"}]}"#,
            .invalidEntry(format: "expanded", index: 0, reason: .invalidSetAbbreviation)
        )
        assertThrows(
            #"{"schemaVersion": 1, "expanded": ["X"]}"#,
            .invalidEntry(format: "expanded", index: 0, reason: .notObject)
        )
    }

    func test_duplicateEntry_rejected() {
        assertThrows(
            """
            {"schemaVersion": 1, "expanded": [
              {"cardName": "Example Card", "setAbbreviation": "ROS"},
              {"cardName": "example card", "setAbbreviation": "ros"}
            ]}
            """,
            .duplicateEntry(format: "expanded", index: 1)
        )
    }

    func test_emptyBanListAndBadDate_rejected() {
        assertThrows(#"{"schemaVersion": 1, "standard": [], "expanded": []}"#, .emptyBanList)
        assertThrows(
            #"{"schemaVersion": 1, "updatedAt": "17/12/2026", "expanded": [{"cardName": "X"}]}"#,
            .invalidUpdatedAt("17/12/2026")
        )
        assertThrows(
            #"{"schemaVersion": 1, "updatedAt": "2026-02-30", "expanded": [{"cardName": "X"}]}"#,
            .invalidUpdatedAt("2026-02-30")
        )
    }

    func test_oversizedFile_rejectedBeforeParsing() {
        let data = Data(repeating: 0x20, count: ParseBanListDocumentUseCase.maxFileBytes + 1)
        XCTAssertThrowsError(try useCase.execute(data: data)) { error in
            XCTAssertEqual(
                error as? BanListImportError,
                .fileTooLarge(limitBytes: ParseBanListDocumentUseCase.maxFileBytes)
            )
        }
    }

    func test_importedBan_appliesOnlyToItsFormat() throws {
        let document = try parse("""
        {"schemaVersion": 1, "expanded": [
          {"cardName": "Banned Card", "setAbbreviation": "PLS"}
        ]}
        """)
        let card = TestCardFactory.make(.init(
            id: "bw7-2", name: "Banned Card", setCode: "bw7",
            setAbbreviation: "PLS", regulationMark: "I"
        ))
        let legality = ResolveCardFormatLegalityUseCase()
        let banLists = document.banLists
        XCTAssertEqual(
            legality.resolve(card: card, format: .expanded, banList: banLists.banList(for: .expanded)),
            .illegal
        )
        XCTAssertEqual(
            legality.resolve(card: card, format: .standard, banList: banLists.banList(for: .standard)),
            .legal
        )
        XCTAssertEqual(
            legality.resolve(card: card, format: .unlimited, banList: banLists.banList(for: .unlimited)),
            .legal
        )
        XCTAssertFalse(legality.execute(
            card: card, format: .expanded, banList: banLists.banList(for: .expanded)
        ))
    }
}
