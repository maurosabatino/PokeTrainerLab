import XCTest
@testable import PokeTrainerDataCLI

final class DataQualityValidatorTests: XCTestCase {
    func test_variantIDEmptyIsBlockingError() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(variantID: "")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertTrue(report.issues.contains { $0.severity == .error && $0.code == "card_missing_variant_id" })
    }

    func test_duplicateVariantIDIsBlockingError() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [
                card(id: "one", variantID: "duplicate"),
                card(id: "two", variantID: "duplicate")
            ]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertTrue(report.issues.contains { $0.severity == .error && $0.code == "duplicate_variant_id" })
    }

    func test_unknownCardTypeIsWarning() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(cardType: "UNKNOWN")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertTrue(report.issues.contains { $0.severity == .warning && $0.code == "card_type_unknown" })
    }

    func test_persistedCardTypesAreCountedAndCheckedForMissingDetails() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [
                card(id: "pokemon", cardType: "pokemon", variantID: "pokemon"),
                card(id: "trainer", cardType: "trainer", variantID: "trainer"),
                card(id: "energy", cardType: "energy", variantID: "energy"),
                card(id: "unknown", cardType: "unknown", variantID: "unknown")
            ]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertEqual(report.summary.pokemonCount, 1)
        XCTAssertEqual(report.summary.trainerCount, 1)
        XCTAssertEqual(report.summary.energyCount, 1)
        XCTAssertEqual(report.summary.unknownTypeCount, 1)
        XCTAssertTrue(report.issues.contains { $0.code == "card_type_unknown" })
        XCTAssertTrue(report.issues.contains { $0.code == "trainer_missing_details" })
        XCTAssertTrue(report.issues.contains { $0.code == "energy_missing_details" })
    }

    func test_exitCodeFailsWhenBlockingErrorsExist() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(variantID: "")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertEqual(DataQualityValidator().exitCode(for: report), .validationFailed)
    }

    func test_missingLocalizedRulesWithEnglishRulesUsesFallbackAvailableCode() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [
                card(rulesJSON: "[]"),
                card(id: "sv10-001_en-US", language: "en-US", variantID: "sv10-001_en-US", rulesJSON: "[{}]")
            ]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertTrue(report.issues.contains { $0.code == "fallback_rules_available" })
        XCTAssertFalse(report.issues.contains { $0.code == "card_missing_rule_blocks" && $0.entityID == "sv10-001_it-IT" })
    }

    func test_missingLocalizedRulesWithoutEnglishCardUsesNoFallbackCode() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(rulesJSON: "[]")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertTrue(report.issues.contains { $0.code == "missing_rules_no_fallback" })
    }

    func test_missingLocalizedRulesWithEmptyEnglishRulesUsesProviderGapCode() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [
                card(rulesJSON: "[]"),
                card(id: "sv10-001_en-US", language: "en-US", variantID: "sv10-001_en-US", rulesJSON: "[]")
            ]),
            databasePath: "test.sqlite",
            scope: .database
        )

        XCTAssertTrue(report.issues.contains { $0.code == "provider_gap_all_languages" })
    }

    private func snapshot(cards: [CardDiagnosticRow]) -> DataQualitySnapshot {
        DataQualitySnapshot(
            series: [SeriesDiagnosticRow(id: "sv", name: "Scarlet & Violet", numberOfSet: 1)],
            sets: [SetDiagnosticRow(code: "sv10", language: "it-IT", name: "Rivali Predestinati", recordsCount: 182)],
            cards: cards,
            ownerships: []
        )
    }

    private func card(
        id: String = "sv10-001_it-IT",
        language: String = "it-IT",
        cardType: String = "POKEMON",
        variantID: String = "sv10-001_it-IT",
        rulesJSON: String = "[{}]"
    ) -> CardDiagnosticRow {
        CardDiagnosticRow(
            id: id,
            language: language,
            setCode: "sv10",
            name: "Bulbasaur",
            cardType: cardType,
            collectorNumber: "001",
            rarity: "Comune",
            variantID: variantID,
            functionalCardID: "func_bulbasaur",
            deckLimitID: "deck_bulbasaur",
            imageFront: "https://example.com/card.webp",
            pokemonDetailsJSON: "{}",
            trainerDetailsJSON: nil,
            energyDetailsJSON: nil,
            rulesJSON: rulesJSON,
            sourceProvider: "tcgDex"
        )
    }
}
