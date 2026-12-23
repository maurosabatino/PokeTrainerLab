import Foundation
import Testing
@testable import PokeTrainerDataCLI

@Suite(.serialized)
final class DataQualityValidatorTests {
    @Test
    func test_variantIDEmptyIsBlockingError() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(variantID: "")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        #expect(report.issues.contains { $0.severity == .error && $0.code == "card_missing_variant_id" })
    }

    @Test
    func test_duplicateVariantIDIsBlockingError() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [
                card(id: "one", variantID: "duplicate"),
                card(id: "two", variantID: "duplicate")
            ]),
            databasePath: "test.sqlite",
            scope: .database
        )

        #expect(report.issues.contains { $0.severity == .error && $0.code == "duplicate_variant_id" })
    }

    @Test
    func test_unknownCardTypeIsWarning() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(cardType: "UNKNOWN")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        #expect(report.issues.contains { $0.severity == .warning && $0.code == "card_type_unknown" })
    }

    @Test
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

        #expect((report.summary.pokemonCount) == 1)
        #expect((report.summary.trainerCount) == 1)
        #expect((report.summary.energyCount) == 1)
        #expect((report.summary.unknownTypeCount) == 1)
        #expect(report.issues.contains { $0.code == "card_type_unknown" })
        #expect(report.issues.contains { $0.code == "trainer_missing_details" })
        #expect(report.issues.contains { $0.code == "energy_missing_details" })
    }

    @Test
    func test_exitCodeFailsWhenBlockingErrorsExist() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(variantID: "")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        #expect((DataQualityValidator().exitCode(for: report)) == .validationFailed)
    }

    @Test
    func test_missingLocalizedRulesWithEnglishRulesUsesFallbackAvailableCode() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [
                card(rulesJSON: "[]"),
                card(id: "sv10-001_en-US", language: "en-US", variantID: "sv10-001_en-US", rulesJSON: "[{}]")
            ]),
            databasePath: "test.sqlite",
            scope: .database
        )

        #expect(report.issues.contains { $0.code == "fallback_rules_available" })
        #expect(!(report.issues.contains { $0.code == "card_missing_rule_blocks" && $0.entityID == "sv10-001_it-IT" }))
    }

    @Test
    func test_missingLocalizedRulesWithoutEnglishCardUsesNoFallbackCode() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [card(rulesJSON: "[]")]),
            databasePath: "test.sqlite",
            scope: .database
        )

        #expect(report.issues.contains { $0.code == "missing_rules_no_fallback" })
    }

    @Test
    func test_missingLocalizedRulesWithEmptyEnglishRulesUsesProviderGapCode() {
        let report = DataQualityValidator().validate(
            snapshot: snapshot(cards: [
                card(rulesJSON: "[]"),
                card(id: "sv10-001_en-US", language: "en-US", variantID: "sv10-001_en-US", rulesJSON: "[]")
            ]),
            databasePath: "test.sqlite",
            scope: .database
        )

        #expect(report.issues.contains { $0.code == "provider_gap_all_languages" })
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
