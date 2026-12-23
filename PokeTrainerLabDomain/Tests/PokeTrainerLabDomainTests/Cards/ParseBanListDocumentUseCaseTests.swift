import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ParseBanListDocumentUseCaseTests {
    private let useCase = ParseBanListDocumentUseCase()

    private func parse(_ json: String) throws -> BanListDocument {
        try useCase.execute(data: Data(json.utf8))
    }

    private func assertThrows(_ json: String, _ expected: BanListImportError) {
        #expect() { _ = try parse(json) } throws: { error in
            #expect((error as? BanListImportError) == expected)
            return true
        }
    }

    @Test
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
        #expect((document.schemaVersion) == 1)
        #expect((document.updatedAt) == "2026-12-17")
        #expect(document.standard.isEmpty)
        #expect((document.expanded.count) == 2)
        // Abbreviations are normalised to the uppercase form cards carry.
        #expect((document.expanded.first?.setAbbreviation) == "ROS")
        #expect((document.totalEntryCount) == 2)
    }

    @Test
    func test_minimalDocument_defaultsOptionalFields() throws {
        let document = try parse("""
        {"schemaVersion": 1, "expanded": [{"cardName": "Example Card"}]}
        """)
        #expect((document.source) == nil)
        #expect((document.updatedAt) == nil)
        #expect((document.banLists.expanded.entries.count) == 1)
        #expect(document.banLists.standard.entries.isEmpty)
        #expect(document.banLists.banList(for: .unlimited).entries.isEmpty)
    }

    @Test
    func test_emptyAndInvalidJSON_rejected() {
        #expect() { _ = try useCase.execute(data: Data()) } throws: { error in
            #expect((error as? BanListImportError) == .emptyFile)
            return true
        }
        assertThrows("not json", .invalidJSON)
        assertThrows("[1, 2]", .rootNotObject)
    }

    @Test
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

    @Test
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

    @Test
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

    @Test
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

    @Test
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

    @Test
    func test_oversizedFile_rejectedBeforeParsing() {
        let data = Data(repeating: 0x20, count: ParseBanListDocumentUseCase.maxFileBytes + 1)
        #expect() { _ = try useCase.execute(data: data) } throws: { error in
            #expect((error as? BanListImportError) == .fileTooLarge(limitBytes: ParseBanListDocumentUseCase.maxFileBytes))
            return true
        }
    }

    @Test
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
        #expect((legality.resolve(card: card, format: .expanded, banList: banLists.banList(for: .expanded))) == .illegal)
        #expect((legality.resolve(card: card, format: .standard, banList: banLists.banList(for: .standard))) == .legal)
        #expect((legality.resolve(card: card, format: .unlimited, banList: banLists.banList(for: .unlimited))) == .legal)
        #expect(!(legality.execute(
            card: card, format: .expanded, banList: banLists.banList(for: .expanded)
        )))
    }
}
