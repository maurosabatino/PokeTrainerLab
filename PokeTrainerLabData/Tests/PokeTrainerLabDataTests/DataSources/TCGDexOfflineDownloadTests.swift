import PokeTrainerLabDomain
import Foundation
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class TCGDexOfflineDownloadTests {
    @Test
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
        #expect((outcome.value.count) == 1)
        #expect(!(outcome.isPartial))
        #expect(outcome.isComplete)
        #expect((recorder.values.map(\.0)) == [1, 2])
        #expect((recorder.values.map(\.1)) == [2, 2])
    }

    /// Japanese sets exist only in the ja catalog (SV1V has no English
    /// printing): fetchCards must route canonical identity through ja,
    /// never through en, and make a single detail pass.
    @Test
    func test_japaneseSetFetchesThroughJapaneseCatalogOnly() async throws {
        let detail = Data(#"""
        {"id":"SV1V-001","localId":"001","name":"クヌギダマ","category":"Pokemon",
         "image":"https://assets.tcgdex.net/ja/SV/SV1V/001",
         "set":{"id":"SV1V","name":"バイオレットex"},
         "variants":{"normal":true,"reverse":false,"holo":false}}
        """#.utf8)
        let client = OfflineHTTPStub(responses: [
            "/v2/ja/sets/SV1V": .data(setPayload(ids: ["SV1V-001"])),
            "/v2/ja/cards/SV1V-001": .data(detail)
        ])
        let outcome = try await TCGDexCardDataSource(httpClient: client)
            .fetchCards(setCode: "SV1V", language: .japanese)
        #expect((outcome.value.count) == 1)
        #expect(outcome.isComplete)
        #expect((outcome.value.first?.language) == .japanese)
        #expect((outcome.value.first?.setCode) == "SV1V")
        #expect((outcome.value.first?.name) == "クヌギダマ")
    }

    @Test
    func test_missingEnglishCardReturnsExplicitPartialSet() async throws {
        let client = try OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001", "sv01-002"])),
            "/v2/en/cards/sv01-001": .data(FixtureLoader.data("tcgdex_card_sv01-001_en"))
        ])
        let outcome = try await TCGDexCardDataSource(httpClient: client)
            .fetchCards(setCode: "sv01", language: .english)
        #expect((outcome.value.count) == 1, Comment(rawValue: "obtained cards are returned"))
        #expect(outcome.isPartial)
        #expect(!(outcome.isComplete), Comment(rawValue: "missing canonical cards must stay retryable, never complete"))
        let coverage = try #require(outcome.coverage.first { $0.scope == .cards })
        #expect((coverage.expectedCount) == 2)
        #expect((coverage.obtainedCount) == 1)
        #expect((coverage.setCode) == "sv01")
        #expect((coverage.failures.map(\.itemID)) == ["sv01-002"])
        #expect((coverage.failures.first?.kind) == .notFound)
    }

    @Test
    func test_missingTranslationIsBestEffortPartialButTransportFailureBlocks() async throws {
        let detail = try FixtureLoader.data("tcgdex_card_sv01-001_en")
        let responses: [String: OfflineHTTPStub.Response] = [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001"])),
            "/v2/en/cards/sv01-001": .data(detail)
        ]
        let missing = TCGDexCardDataSource(httpClient: OfflineHTTPStub(responses: responses))
        let fallback = try await missing.fetchCards(setCode: "sv01", language: .appDefault)
        #expect((fallback.value.count) == 1)
        #expect(fallback.isPartial, Comment(rawValue: "missing translation is reported, not hidden"))
        #expect(fallback.isComplete, Comment(rawValue: "genuine missing translation does not block the set"))
        let fallbackCoverage = try #require(fallback.coverage.first { $0.scope == .localizedCards })
        #expect((fallbackCoverage.expectedCount) == 1)
        #expect((fallbackCoverage.obtainedCount) == 0)
        #expect((fallbackCoverage.requirement) == .bestEffort)
        #expect((fallbackCoverage.failures.first?.kind) == .notFound)

        var timeout = responses
        timeout["/v2/it/cards/sv01-001"] = .timeout
        let timedOut = try await TCGDexCardDataSource(httpClient: OfflineHTTPStub(responses: timeout))
            .fetchCards(setCode: "sv01", language: .appDefault)
        #expect((timedOut.value.count) == 1, Comment(rawValue: "English fallback card is still returned"))
        #expect(timedOut.isPartial)
        #expect(!(timedOut.isComplete), Comment(rawValue: "a network failure must not be treated as a missing translation"))
        let timeoutCoverage = try #require(timedOut.coverage.first { $0.scope == .localizedCards })
        #expect((timeoutCoverage.requirement) == .required)
        #expect((timeoutCoverage.failures.first?.kind) == .transport)
    }

    @Test
    func test_cancellationPropagatesOutOfCardTaskGroup() async throws {
        let client = OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(setPayload(ids: ["sv01-001"])),
            "/v2/en/cards/sv01-001": .cancelled
        ])
        do {
            _ = try await TCGDexCardDataSource(httpClient: client).fetchCards(setCode: "sv01", language: .english)
            Issue.record(Comment(rawValue: "Cancellation must propagate"))
        } catch { #expect(error is CancellationError) }
    }

    @Test
    func test_declaredNonemptySetWithoutCardListIsRetryable() async throws {
        let client = OfflineHTTPStub(responses: [
            "/v2/en/sets/sv01": .data(Data(#"{"id":"sv01","cardCount":{"official":1,"total":1},"cards":[]}"#.utf8))
        ])
        do {
            _ = try await TCGDexCardDataSource(httpClient: client).fetchCards(setCode: "sv01", language: .english)
            Issue.record(Comment(rawValue: "A nonempty set with no cards is not complete"))
        } catch { #expect(error is CardDataSourceError) }
    }

    /// Sliding window, not closed chunks: with a window of 2 and the
    /// first card slow, the third request must start when the second
    /// lands — a chunked fetcher would wait for the straggler.
    @Test
    func test_slidingWindowDoesNotWaitForStraggler() async throws {
        let client = try ConcurrencyHTTPStub(
            sets: ["sv01": ["sv01-001", "sv01-002", "sv01-003"]],
            slowCardIDs: ["sv01-001"],
            delay: .milliseconds(400)
        )
        let recorder = LockedDownloadProgress()
        let source = TCGDexCardDataSource(httpClient: client, maxConcurrentFetches: 2)
        let outcome = try await source.fetchCards(setCode: "sv01", language: .english) { done, total in
            recorder.record(done: done, total: total)
        }
        #expect((outcome.value.count) == 3)
        #expect(outcome.isComplete)
        #expect((recorder.values.map(\.0)) == [1, 2, 3], Comment(rawValue: "progress counts landed results as before"))
        let events = await client.events
        let thirdStart = try #require(events.firstIndex(of: "start:sv01-003"))
        let firstFinish = try #require(events.firstIndex(of: "finish:sv01-001"))
        #expect(thirdStart < firstFinish, Comment(rawValue: "window slides instead of waiting for the chunk"))
    }

    /// Two concurrent set syncs share the gate: their windows must not
    /// sum past the global limit.
    @Test
    func test_concurrentBatchesShareGlobalGateLimit() async throws {
        let client = try ConcurrencyHTTPStub(
            sets: [
                "sv01": ["sv01-001", "sv01-002", "sv01-003", "sv01-004"],
                "sv02": ["sv02-001", "sv02-002", "sv02-003", "sv02-004"]
            ],
            slowCardIDs: [],
            delay: .milliseconds(80)
        )
        let source = TCGDexCardDataSource(
            httpClient: client,
            maxConcurrentFetches: 6,
            gate: DownloadConcurrencyGate(limit: 2)
        )
        async let first = source.fetchCards(setCode: "sv01", language: .english)
        async let second = source.fetchCards(setCode: "sv02", language: .english)
        let outcomes = try await (first, second)
        #expect((outcomes.0.value.count) == 4)
        #expect((outcomes.1.value.count) == 4)
        let peak = await client.peakCardRequests
        #expect(peak <= 2, Comment(rawValue: "windows of concurrent batches must not sum"))
    }

    /// Cancelling a batch whose second request is still queued in the
    /// gate: the queued request never reaches the client and the gate
    /// stays usable (no leaked permit).
    @Test
    func test_cancellationRemovesQueuedGateWaiter() async throws {
        let client = try ConcurrencyHTTPStub(
            sets: ["sv01": ["sv01-001", "sv01-002"]],
            slowCardIDs: ["sv01-001", "sv01-002"],
            delay: .milliseconds(400)
        )
        let source = TCGDexCardDataSource(
            httpClient: client,
            maxConcurrentFetches: 2,
            gate: DownloadConcurrencyGate(limit: 1)
        )
        let fetch = Task { try await source.fetchCards(setCode: "sv01", language: .english) }
        await waitUntil { await client.events.contains("start:sv01-001") }
        fetch.cancel()
        do {
            _ = try await fetch.value
            Issue.record(Comment(rawValue: "Cancellation must propagate"))
        } catch {
            #expect(error is CancellationError)
        }
        let events = await client.events
        #expect(!(events.contains("start:sv01-002")), Comment(rawValue: "queued waiter never reaches the client"))
        let retry = try await source.fetchCards(setCode: "sv01", language: .english)
        #expect((retry.value.count) == 2, Comment(rawValue: "gate permit was not leaked by cancellation"))
    }

    private func waitUntil(_ condition: @Sendable () async -> Bool) async {
        for _ in 0 ..< 400 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record(Comment(rawValue: "condition not met within deadline"))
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

/// Detail stub for concurrency tests: serves the card fixture with the
/// requested id substituted, optionally delaying card responses, and
/// records start/finish events plus the peak of simultaneous card
/// requests. Actor reentrancy at the delay is what lets requests
/// overlap exactly like the real client.
private actor ConcurrencyHTTPStub: HTTPDataClient {
    private let sets: [String: [String]]
    private let slowCardIDs: Set<String>
    private let delay: Duration
    private let detailTemplate: String
    private(set) var events: [String] = []
    private(set) var peakCardRequests = 0
    private var activeCardRequests = 0

    init(sets: [String: [String]], slowCardIDs: Set<String>, delay: Duration) throws {
        self.sets = sets
        self.slowCardIDs = slowCardIDs
        self.delay = delay
        detailTemplate = try String(decoding: FixtureLoader.data("tcgdex_card_sv01-001_en"), as: UTF8.self)
    }

    func data(from url: URL) async throws -> Data {
        if url.path.contains("/sets/") {
            let setCode = url.lastPathComponent
            let cards = (sets[setCode] ?? []).map { ["id": $0] }
            let payload: [String: Any] = ["id": setCode, "name": "Test", "cards": cards]
            return (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        }
        let cardID = url.lastPathComponent
        activeCardRequests += 1
        peakCardRequests = max(peakCardRequests, activeCardRequests)
        events.append("start:\(cardID)")
        if slowCardIDs.isEmpty || slowCardIDs.contains(cardID) {
            do {
                try await Task.sleep(for: delay)
            } catch {
                activeCardRequests -= 1
                throw error
            }
        }
        activeCardRequests -= 1
        events.append("finish:\(cardID)")
        let detail = detailTemplate.replacingOccurrences(
            of: "\"id\":\"sv01-001\"", with: "\"id\":\"\(cardID)\""
        )
        return Data(detail.utf8)
    }
}
