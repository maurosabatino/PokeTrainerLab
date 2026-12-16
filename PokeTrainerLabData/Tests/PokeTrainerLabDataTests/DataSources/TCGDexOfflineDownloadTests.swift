import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

final class TCGDexOfflineDownloadTests: XCTestCase {
    func test_progressCountsEnglishAndTranslatedRequests() async throws {
        let detail = try FixtureLoader.data("tcgdex_card_sv01-001_en")
        let client = OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001"])),
            "/v2/en/cards/sv01-001": .data(detail),
            "/v2/it/cards/sv01-001": .data(detail)
        ])
        let recorder = LockedDownloadProgress()
        let source = TCGDexCardDataSource(httpClient: client, maxConcurrentFetches: 1)
        let outcome = try await source.fetchCards(setCode: "sv01", language: .appDefault) { done, total in
            recorder.record(done: done, total: total)
        }
        XCTAssertEqual(outcome.value.count, 1)
        XCTAssertFalse(outcome.isPartial)
        XCTAssertTrue(outcome.isComplete)
        XCTAssertEqual(recorder.values.map(\.0), [1, 2])
        XCTAssertEqual(recorder.values.map(\.1), [2, 2])
    }

    func test_missingEnglishCardReturnsExplicitPartialSet() async throws {
        let client = try OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001", "sv01-002"])),
            "/v2/en/cards/sv01-001": .data(FixtureLoader.data("tcgdex_card_sv01-001_en"))
        ])
        let outcome = try await TCGDexCardDataSource(httpClient: client)
            .fetchCards(setCode: "sv01", language: .english)
        XCTAssertEqual(outcome.value.count, 1, "obtained cards are returned")
        XCTAssertTrue(outcome.isPartial)
        XCTAssertFalse(outcome.isComplete, "missing canonical cards must stay retryable, never complete")
        let coverage = try XCTUnwrap(outcome.coverage.first { $0.scope == .cards })
        XCTAssertEqual(coverage.expectedCount, 2)
        XCTAssertEqual(coverage.obtainedCount, 1)
        XCTAssertEqual(coverage.setCode, "sv01")
        XCTAssertEqual(coverage.failures.map(\.itemID), ["sv01-002"])
        XCTAssertEqual(coverage.failures.first?.kind, .notFound)
    }

    func test_missingTranslationIsBestEffortPartialButTransportFailureBlocks() async throws {
        let detail = try FixtureLoader.data("tcgdex_card_sv01-001_en")
        let responses: [String: OfflineHTTPStub.Response] = [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001"])),
            "/v2/en/cards/sv01-001": .data(detail)
        ]
        let missing = TCGDexCardDataSource(httpClient: OfflineHTTPStub(responses: responses))
        let fallback = try await missing.fetchCards(setCode: "sv01", language: .appDefault)
        XCTAssertEqual(fallback.value.count, 1)
        XCTAssertTrue(fallback.isPartial, "missing translation is reported, not hidden")
        XCTAssertTrue(fallback.isComplete, "genuine missing translation does not block the set")
        let fallbackCoverage = try XCTUnwrap(fallback.coverage.first { $0.scope == .localizedCards })
        XCTAssertEqual(fallbackCoverage.expectedCount, 1)
        XCTAssertEqual(fallbackCoverage.obtainedCount, 0)
        XCTAssertEqual(fallbackCoverage.requirement, .bestEffort)
        XCTAssertEqual(fallbackCoverage.failures.first?.kind, .notFound)

        var timeout = responses
        timeout["/v2/it/cards/sv01-001"] = .timeout
        let timedOut = try await TCGDexCardDataSource(httpClient: OfflineHTTPStub(responses: timeout))
            .fetchCards(setCode: "sv01", language: .appDefault)
        XCTAssertEqual(timedOut.value.count, 1, "English fallback card is still returned")
        XCTAssertTrue(timedOut.isPartial)
        XCTAssertFalse(timedOut.isComplete, "a network failure must not be treated as a missing translation")
        let timeoutCoverage = try XCTUnwrap(timedOut.coverage.first { $0.scope == .localizedCards })
        XCTAssertEqual(timeoutCoverage.requirement, .required)
        XCTAssertEqual(timeoutCoverage.failures.first?.kind, .transport)
    }

    func test_cancellationPropagatesOutOfCardTaskGroup() async throws {
        let client = OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001"])),
            "/v2/en/cards/sv01-001": .cancelled
        ])
        do {
            _ = try await TCGDexCardDataSource(httpClient: client).fetchCards(setCode: "sv01", language: .english)
            XCTFail("Cancellation must propagate")
        } catch { XCTAssertTrue(error is CancellationError) }
    }

    func test_declaredNonemptySetWithoutCardListIsRetryable() async throws {
        let client = OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(Data(#"{"id":"sv01","cardCount":{"official":1,"total":1},"cards":[]}"#.utf8))
        ])
        do {
            _ = try await TCGDexCardDataSource(httpClient: client).fetchCards(setCode: "sv01", language: .english)
            XCTFail("A nonempty set with no cards is not complete")
        } catch { XCTAssertTrue(error is CardDataSourceError) }
    }

    private func setPayload(ids: [String]) -> Data {
        let cards = ids.map { ["id": $0] }
        return (try? JSONSerialization.data(withJSONObject: ["id": "sv01", "name": "Test", "cards": cards])) ?? Data()
    }
}

private actor OfflineHTTPStub: HTTPDataClient {
    enum Response: Sendable { case data(Data), timeout, cancelled }
    let responses: [String: Response]
    init(responses: [String: Response]) {
        self.responses = responses
    }

    func data(from url: URL) async throws -> Data {
        switch responses[url.path] {
        case let .data(data): data
        case .timeout: throw URLError(.timedOut)
        case .cancelled: throw CancellationError()
        case nil: throw CardDataSourceError.httpStatus(code: 404, message: "Not found")
        }
    }
}

/// The synchronous callback can be invoked from a task-group consumer; all state is lock-protected.
private final class LockedDownloadProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [(Int, Int)] = []
    var values: [(Int, Int)] {
        lock.withLock { storage }
    }

    func record(done: Int, total: Int) {
        lock.withLock { storage.append((done, total)) }
    }
}
