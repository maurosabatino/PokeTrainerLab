import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerDataCLI

final class ResolvedDataQualityAnalyzerTests: XCTestCase {
    func test_analyzeComparesRawAndResolvedRulesBySet() {
        let rawCards = [
            rawCard(id: "bw7-001_it-IT", language: "it-IT", setCode: "bw7", collectorNumber: "001/153", rulesJSON: "[]"),
            rawCard(id: "bw7-002_it-IT", language: "it-IT", setCode: "bw7", collectorNumber: "002/153", rulesJSON: "[]"),
            rawCard(id: "sv10-001_it-IT", language: "it-IT", setCode: "sv10", collectorNumber: "001/182", rulesJSON: "[]"),
            rawCard(id: "bw7-001_en-US", language: "en-US", setCode: "bw7", collectorNumber: "001/153", rulesJSON: "[{}]"),
            rawCard(id: "bw7-002_en-US", language: "en-US", setCode: "bw7", collectorNumber: "002/153", rulesJSON: "[]")
        ]
        let resolvedCards = [
            card(id: "bw7-001_it-IT", language: .init(identifier: "it-IT"), setCode: "bw7", rules: [
                .textBox(CardTextBox(kind: "effect", text: "Recovered"))
            ]),
            card(id: "bw7-002_it-IT", language: .init(identifier: "it-IT"), setCode: "bw7", rules: []),
            card(id: "sv10-001_it-IT", language: .init(identifier: "it-IT"), setCode: "sv10", rules: [])
        ]

        let report = ResolvedDataQualityAnalyzer().analyze(ResolvedDataQualityAnalyzer.Input(
            databasePath: "db.sqlite",
            primaryLanguage: "it-IT",
            fallbackLanguage: "en-US",
            rawCards: rawCards,
            resolvedCards: resolvedCards
        ))

        XCTAssertEqual(report.rawPrimaryCardsCount, 3)
        XCTAssertEqual(report.fallbackCardsCount, 2)
        XCTAssertEqual(report.rawMissingRules, 3)
        XCTAssertEqual(report.resolvedMissingRules, 2)
        XCTAssertEqual(report.rulesRecoveredByFallback, 1)
        XCTAssertEqual(report.unresolvedMissingRules, 2)
        XCTAssertEqual(
            report.sets,
            [
                ResolvedSetQualityRow(
                    setCode: "bw7",
                    rawMissingRules: 2,
                    recoveredByFallback: 1,
                    stillMissingAfterResolve: 1
                ),
                ResolvedSetQualityRow(
                    setCode: "sv10",
                    rawMissingRules: 1,
                    recoveredByFallback: 0,
                    stillMissingAfterResolve: 1
                )
            ]
        )
    }

    func test_renderIncludesResolvedMetricsAndSetTable() {
        let report = ResolvedDataQualityReport(
            databasePath: "db.sqlite",
            generatedAt: Date(timeIntervalSince1970: 0),
            primaryLanguage: "it-IT",
            fallbackLanguage: "en-US",
            rawPrimaryCardsCount: 10,
            fallbackCardsCount: 10,
            rawMissingRules: 4,
            resolvedMissingRules: 1,
            rulesRecoveredByFallback: 3,
            unresolvedMissingRules: 1,
            sets: [
                ResolvedSetQualityRow(
                    setCode: "bw7",
                    rawMissingRules: 4,
                    recoveredByFallback: 3,
                    stillMissingAfterResolve: 1
                )
            ]
        )

        let markdown = MarkdownResolvedReportRenderer().render(report)

        XCTAssertTrue(markdown.contains("# Resolved Data Quality Report"))
        XCTAssertTrue(markdown.contains("* raw primary cards count: 10"))
        XCTAssertTrue(markdown.contains("* rules recovered by fallback: 3"))
        XCTAssertTrue(markdown.contains("| bw7 | 4 | 3 | 1 |"))
    }

    private func rawCard(
        id: String,
        language: String,
        setCode: String,
        collectorNumber: String,
        rulesJSON: String
    ) -> ResolvedRawCardRow {
        ResolvedRawCardRow(
            id: id,
            language: language,
            setCode: setCode,
            collectorNumber: collectorNumber,
            rulesJSON: rulesJSON
        )
    }

    private func card(
        id: String,
        language: CardLanguage,
        setCode: String,
        rules: [CardRuleBlock]
    ) -> PokemonCard {
        let identity = CardIdentity(
            variantID: id,
            functionalCardID: "func_\(id)",
            deckLimitID: "deck_\(id)",
            localizedNameKey: "loc_\(id)"
        )
        return PokemonCard(
            id: id,
            identity: identity,
            name: "Test",
            cardType: .pokemon,
            language: language,
            setCode: setCode,
            setAbbreviation: "TST",
            collectorNumber: CollectorNumber(full: "001/100", numerator: "001", denominator: "100", numeric: 1),
            sourceMetadata: CardSourceMetadata(provider: .tcgDex),
            images: CardImages(front: nil),
            rules: rules
        )
    }
}
