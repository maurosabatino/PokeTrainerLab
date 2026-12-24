import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class SyncCoverageTests {
    private let italian = CardLanguage(identifier: "it-IT")

    private func failure(itemID: String) -> SyncDetailFailure {
        SyncDetailFailure(
            scope: .cards, language: italian, setCode: "sv10",
            itemID: itemID, kind: .transport, message: "boom"
        )
    }

    @Test
    func test_completeCoverage_isNotPartialAndIsComplete() {
        let coverage = SyncCoverage.complete(scope: .cards, language: italian, setCode: "sv10", count: 10)
        #expect(!(coverage.isPartial))
        #expect(coverage.isComplete)
        #expect(!(coverage.isBlockingPartial))
        #expect((coverage.completenessRatio) == 1)
        #expect((coverage.missingCount) == 0)
    }

    @Test
    func test_belowDefaultThreshold_isPartialAndNotComplete() {
        let coverage = SyncCoverage(
            scope: .cards, language: italian, setCode: "sv10",
            expectedCount: 10, obtainedCount: 9, failures: [failure(itemID: "sv10-010")]
        )
        #expect(coverage.isPartial)
        #expect(!(coverage.isComplete), Comment(rawValue: "default threshold is 100%: a set below it is not complete"))
        #expect(coverage.isBlockingPartial)
        #expect((coverage.missingCount) == 1)
        #expect(isApproximatelyEqual(coverage.completenessRatio, 0.9, accuracy: 0.0001))
    }

    @Test
    func test_customThreshold_canBePartialButCompleteEnough() {
        let coverage = SyncCoverage(
            scope: .cards, language: italian, setCode: "sv10",
            expectedCount: 10, obtainedCount: 9, failures: [failure(itemID: "sv10-010")],
            completenessThreshold: 0.9
        )
        #expect(coverage.isPartial, Comment(rawValue: "missing data stays visible even above the threshold"))
        #expect(coverage.isComplete)
        #expect(!(coverage.isBlockingPartial))
    }

    @Test
    func test_bestEffortPartial_doesNotBlockCompletion() {
        let coverage = SyncCoverage(
            scope: .localizedCards, language: italian, setCode: "sv10",
            expectedCount: 10, obtainedCount: 0,
            failures: [failure(itemID: "sv10-001")],
            requirement: .bestEffort
        )
        #expect(coverage.isPartial)
        #expect(!(coverage.isComplete))
        #expect(!(coverage.isBlockingPartial))
    }

    @Test
    func test_emptyScopeWithoutFailures_isComplete() {
        let coverage = SyncCoverage(scope: .cards, language: italian, setCode: "empty", expectedCount: 0, obtainedCount: 0)
        #expect(!(coverage.isPartial))
        #expect(coverage.isComplete)
    }

    @Test
    func test_emptyScopeWithFailures_isPartialAndNotComplete() {
        let coverage = SyncCoverage(
            scope: .cards, language: italian, setCode: "empty",
            expectedCount: 0, obtainedCount: 0, failures: [failure(itemID: "x")]
        )
        #expect(coverage.isPartial)
        #expect(!(coverage.isComplete))
    }

    @Test
    func test_fetchOutcome_aggregatesFailuresAndBlockingState() {
        let outcome = SyncFetchOutcome(
            value: [1, 2],
            coverage: [
                .complete(scope: .cards, language: italian, setCode: "sv10", count: 2),
                SyncCoverage(
                    scope: .localizedCards, language: italian, setCode: "sv10",
                    expectedCount: 2, obtainedCount: 1, failures: [failure(itemID: "sv10-002")],
                    requirement: .bestEffort
                )
            ]
        )
        #expect(outcome.isPartial)
        #expect(outcome.isComplete, Comment(rawValue: "best-effort translation gap must not block the set"))
        #expect((outcome.detailFailures.map(\.itemID)) == ["sv10-002"])
    }
}
