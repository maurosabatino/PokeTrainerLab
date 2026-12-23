import Foundation
import Testing
@testable import PokeTrainerDataCLI

@Suite(.serialized)
final class LanguageComparisonAnalyzerTests {
    @Test
    func test_analyzeClassifiesFallbackAvailability() {
        let snapshot = DataQualitySnapshot(
            series: [],
            sets: [],
            cards: [
                card(number: "1", language: "it-IT", rulesJSON: "[]"),
                card(number: "1", language: "en-US", rulesJSON: "[{}]"),
                card(number: "2", language: "it-IT", rulesJSON: "[]"),
                card(number: "2", language: "en-US", rulesJSON: "[]"),
                card(number: "3", language: "it-IT", rulesJSON: "[]")
            ],
            ownerships: []
        )

        let report = LanguageComparisonAnalyzer().analyze(
            snapshot: snapshot,
            setCode: "bw7",
            primaryLanguage: "it-IT",
            fallbackLanguage: "en-US"
        )

        #expect((report.primaryCardsCount) == 3)
        #expect((report.fallbackCardsCount) == 2)
        #expect((report.missingRulesPrimary) == 3)
        #expect((report.missingRulesFallback) == 1)
        #expect((report.fallbackAvailableCount) == 1)
        #expect((report.fallbackUnavailableCount) == 1)
        #expect((report.providerGapAllLanguagesCount) == 1)
        #expect((report.samples.map(\.classification)) == [
            "fallback_rules_available",
            "provider_gap_all_languages",
            "missing_rules_no_fallback"
        ])
    }

    private func card(number: String, language: String, rulesJSON: String) -> CardDiagnosticRow {
        CardDiagnosticRow(
            id: "bw7-\(number)_\(language)",
            language: language,
            setCode: "bw7",
            name: "Card \(number)",
            cardType: "POKEMON",
            collectorNumber: number,
            rarity: "Rare",
            variantID: "bw7-\(number)_\(language)",
            functionalCardID: "func_\(number)",
            deckLimitID: "deck_\(number)",
            imageFront: "https://example.com/\(number).webp",
            pokemonDetailsJSON: "{}",
            trainerDetailsJSON: nil,
            energyDetailsJSON: nil,
            rulesJSON: rulesJSON,
            sourceProvider: "tcgDex"
        )
    }
}
