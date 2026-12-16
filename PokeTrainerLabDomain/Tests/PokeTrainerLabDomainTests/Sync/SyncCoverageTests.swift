import XCTest
@testable import PokeTrainerLabDomain

final class SyncCoverageTests: XCTestCase {
    private let italian = CardLanguage(identifier: "it-IT")

    private func failure(itemID: String) -> SyncDetailFailure {
        SyncDetailFailure(
            scope: .cards, language: italian, setCode: "sv10",
            itemID: itemID, kind: .transport, message: "boom"
        )
    }

    func test_completeCoverage_isNotPartialAndIsComplete() {
        let coverage = SyncCoverage.complete(scope: .cards, language: italian, setCode: "sv10", count: 10)
        XCTAssertFalse(coverage.isPartial)
        XCTAssertTrue(coverage.isComplete)
        XCTAssertFalse(coverage.isBlockingPartial)
        XCTAssertEqual(coverage.completenessRatio, 1)
        XCTAssertEqual(coverage.missingCount, 0)
    }

    func test_belowDefaultThreshold_isPartialAndNotComplete() {
        let coverage = SyncCoverage(
            scope: .cards, language: italian, setCode: "sv10",
            expectedCount: 10, obtainedCount: 9, failures: [failure(itemID: "sv10-010")]
        )
        XCTAssertTrue(coverage.isPartial)
        XCTAssertFalse(coverage.isComplete, "default threshold is 100%: a set below it is not complete")
        XCTAssertTrue(coverage.isBlockingPartial)
        XCTAssertEqual(coverage.missingCount, 1)
        XCTAssertEqual(coverage.completenessRatio, 0.9, accuracy: 0.0001)
    }

    func test_customThreshold_canBePartialButCompleteEnough() {
        let coverage = SyncCoverage(
            scope: .cards, language: italian, setCode: "sv10",
            expectedCount: 10, obtainedCount: 9, failures: [failure(itemID: "sv10-010")],
            completenessThreshold: 0.9
        )
        XCTAssertTrue(coverage.isPartial, "missing data stays visible even above the threshold")
        XCTAssertTrue(coverage.isComplete)
        XCTAssertFalse(coverage.isBlockingPartial)
    }

    func test_bestEffortPartial_doesNotBlockCompletion() {
        let coverage = SyncCoverage(
            scope: .localizedCards, language: italian, setCode: "sv10",
            expectedCount: 10, obtainedCount: 0,
            failures: [failure(itemID: "sv10-001")],
            requirement: .bestEffort
        )
        XCTAssertTrue(coverage.isPartial)
        XCTAssertFalse(coverage.isComplete)
        XCTAssertFalse(coverage.isBlockingPartial)
    }

    func test_emptyScopeWithoutFailures_isComplete() {
        let coverage = SyncCoverage(scope: .cards, language: italian, setCode: "empty", expectedCount: 0, obtainedCount: 0)
        XCTAssertFalse(coverage.isPartial)
        XCTAssertTrue(coverage.isComplete)
    }

    func test_emptyScopeWithFailures_isPartialAndNotComplete() {
        let coverage = SyncCoverage(
            scope: .cards, language: italian, setCode: "empty",
            expectedCount: 0, obtainedCount: 0, failures: [failure(itemID: "x")]
        )
        XCTAssertTrue(coverage.isPartial)
        XCTAssertFalse(coverage.isComplete)
    }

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
        XCTAssertTrue(outcome.isPartial)
        XCTAssertTrue(outcome.isComplete, "best-effort translation gap must not block the set")
        XCTAssertEqual(outcome.detailFailures.map(\.itemID), ["sv10-002"])
    }
}
