import XCTest
@testable import PokeTrainerLabDomain

final class VariantComparisonAndExportTests: XCTestCase {
    private func variant(name: String, entries: [(String, Int)]) -> DeckVariant {
        DeckVariant(
            deckID: UUID(),
            name: name,
            entries: entries.map { DeckVariantEntry(deckLimitID: $0.0, quantity: $0.1) }
        )
    }

    private func matches(wins: Int, losses: Int, wentFirst: Bool? = nil) -> [MatchRecord] {
        let win = MatchRecord(
            deckID: nil, opponentArchetype: DeckArchetype(name: "Opp"),
            outcome: .win, wentFirst: wentFirst
        )
        let loss = MatchRecord(
            deckID: nil, opponentArchetype: DeckArchetype(name: "Opp"),
            outcome: .loss, wentFirst: wentFirst
        )
        return Array(repeating: win, count: wins) + Array(repeating: loss, count: losses)
    }

    func testComparisonDiffsListsAndKeepsSampleSizes() {
        let variantA = variant(name: "v1", entries: [("a", 4), ("b", 2)])
        let variantB = variant(name: "v2", entries: [("a", 3), ("c", 1)])
        let comparison = CompareDeckVariantsUseCase().execute(.init(
            variantA: variantA, matchesA: matches(wins: 3, losses: 1),
            variantB: variantB, matchesB: matches(wins: 1, losses: 3)
        ))

        XCTAssertEqual(comparison.diffLines.map(\.deckLimitID), ["a", "b", "c"])
        XCTAssertEqual(comparison.diffLines.first?.quantityInA, 4)
        XCTAssertEqual(comparison.diffLines.first?.quantityInB, 3)
        XCTAssertEqual(comparison.diffLines.first?.deltaFromAToB, -1)
        XCTAssertEqual(comparison.statisticsA.totalMatches, 4)
        XCTAssertEqual(comparison.statisticsB.totalMatches, 4)
        XCTAssertEqual(comparison.winRateDelta, -0.5, accuracy: 0.0001)
        XCTAssertTrue(comparison.hasSmallSample)
        XCTAssertEqual(comparison.intervalsOverlap, true)
    }

    func testComparisonWithoutMatchesHasNoIntervalVerdict() {
        let comparison = CompareDeckVariantsUseCase().execute(.init(
            variantA: variant(name: "v1", entries: [("a", 4)]), matchesA: [],
            variantB: variant(name: "v2", entries: [("a", 4)]),
            matchesB: matches(wins: 20, losses: 0)
        ))

        XCTAssertNil(comparison.intervalsOverlap)
        XCTAssertTrue(comparison.diffLines.isEmpty)
        XCTAssertTrue(comparison.hasSmallSample)
    }

    func testCSVCarriesCountsRateAndWilsonWithEscaping() {
        let useCase = ExportMatchStatisticsUseCase()
        let rows = useCase.rows(.init(slices: [
            .init(scope: .variant, label: "v1, test", matches: matches(wins: 3, losses: 1)),
            .init(scope: .deck, label: "Deck", matches: [])
        ]))
        let csv = useCase.csv(rows: rows)

        XCTAssertTrue(csv.hasPrefix("scope,label,wins,losses,ties,matches,win_rate,wilson_low,wilson_high\n"))
        XCTAssertTrue(csv.contains("variant,\"v1, test\",3,1,0,4,0.7500,"))
        XCTAssertTrue(csv.contains("deck,Deck,0,0,0,0,0.0000,,\n"))
    }

    func testCSVFormulaInjectionLabelsAreNeutralised() {
        let useCase = ExportMatchStatisticsUseCase()
        for label in [
            "=2+5", "+2+5", "-2+5", "@SUM(A1:A9)", "|calc", "%calc",
            "  =2+5", "\t=2+5"
        ] {
            let rows = useCase.rows(.init(slices: [
                .init(scope: .deck, label: label, matches: [])
            ]))
            let csv = useCase.csv(rows: rows)
            XCTAssertTrue(
                csv.contains("deck,'\(label),0,"),
                "label \(label.debugDescription) not neutralised: \(csv)"
            )
        }
        // Ordinary labels are untouched, quoting still applies.
        XCTAssertEqual(CSVFieldEscaper.escape("Pikachu"), "Pikachu")
        XCTAssertEqual(CSVFieldEscaper.escape("a,b"), "\"a,b\"")
        XCTAssertEqual(CSVFieldEscaper.escape("a\rb"), "\"a\rb\"")
        XCTAssertEqual(CSVFieldEscaper.escape("=a,b"), "\"'=a,b\"")
    }
}
