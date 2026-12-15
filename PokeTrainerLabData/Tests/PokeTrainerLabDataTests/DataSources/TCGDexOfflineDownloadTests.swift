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
        let cards = try await source.fetchCards(setCode: "sv01", language: .appDefault) { done, total in
            recorder.record(done: done, total: total)
        }
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(recorder.values.map(\.0), [1, 2])
        XCTAssertEqual(recorder.values.map(\.1), [2, 2])
    }

    func test_missingEnglishCardDoesNotSilentlyReturnPartialSet() async throws {
        let client = try OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001", "sv01-002"])),
            "/v2/en/cards/sv01-001": .data(FixtureLoader.data("tcgdex_card_sv01-001_en"))
        ])
        do {
            _ = try await TCGDexCardDataSource(httpClient: client).fetchCards(setCode: "sv01", language: .english)
            XCTFail("Missing canonical cards must be retryable")
        } catch { XCTAssertTrue(error is CardDataSourceError) }
    }

    func test_missingTranslationFallsBackButTransportFailureDoesNot() async throws {
        let detail = try FixtureLoader.data("tcgdex_card_sv01-001_en")
        let responses: [String: OfflineHTTPStub.Response] = [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001"])),
            "/v2/en/cards/sv01-001": .data(detail)
        ]
        let missing = TCGDexCardDataSource(httpClient: OfflineHTTPStub(responses: responses))
        let fallback = try await missing.fetchCards(setCode: "sv01", language: .appDefault)
        XCTAssertEqual(fallback.count, 1)
        var timeout = responses
        timeout["/v2/it/cards/sv01-001"] = .timeout
        do {
            _ = try await TCGDexCardDataSource(httpClient: OfflineHTTPStub(responses: timeout))
                .fetchCards(setCode: "sv01", language: .appDefault)
            XCTFail("A network failure must not be treated as a missing translation")
        } catch { XCTAssertEqual((error as? URLError)?.code, .timedOut) }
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
