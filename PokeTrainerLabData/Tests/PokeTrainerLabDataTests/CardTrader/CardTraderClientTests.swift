import Foundation
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLabData

/// Scripted transport: queued (status, body, headers) responses, and a
/// record of every request so header/URL hygiene is assertable.
private final class FakeTransport: CardTraderHTTPTransport, @unchecked Sendable {
    struct Stub {
        let status: Int
        let body: String
        var headers: [String: String] = [:]
    }

    private let lock = NSLock()
    private var stubs: [Stub]
    private(set) var requests: [URLRequest] = []

    init(stubs: [Stub]) {
        self.stubs = stubs
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.lock()
        requests.append(request)
        let stub = stubs.isEmpty ? Stub(status: 500, body: "{}") : stubs.removeFirst()
        lock.unlock()
        let url = request.url ?? URL(fileURLWithPath: "/")
        guard let response = HTTPURLResponse(
            url: url, statusCode: stub.status,
            httpVersion: nil, headerFields: stub.headers
        ) else {
            throw CardTraderError.invalidResponse
        }
        return (Data(stub.body.utf8), response)
    }
}

private final class FakeClock: CardTraderClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date) { current = start }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func advance(_ seconds: TimeInterval) {
        lock.lock()
        current = current.addingTimeInterval(seconds)
        lock.unlock()
    }
}

private final class FakeSleeper: CardTraderSleeper, @unchecked Sendable {
    private let clock: FakeClock
    private(set) var sleeps: [TimeInterval] = []

    init(clock: FakeClock) { self.clock = clock }

    func sleep(seconds: TimeInterval) async throws {
        sleeps.append(seconds)
        clock.advance(seconds)
    }
}

private final class MemoryQuoteCache: CardTraderQuoteCaching, @unchecked Sendable {
    private(set) var stored: [String: CardTraderQuote] = [:]

    func cachedQuote(forKey key: String) -> CardTraderQuote? { stored[key] }
    func save(_ quote: CardTraderQuote, forKey key: String) { stored[key] = quote }
    func removeAllQuotes() { stored = [:] }
}

@Suite(.serialized)
final class CardTraderClientTests {
    private let token = "test-jwt-token"
    private var request: CardTraderQuoteRequest {
        CardTraderQuoteRequest(
            blueprintID: 406815, languageCode: "it",
            condition: .nearMintOrBetter
        )
    }

    private func makeClient(
        stubs: [FakeTransport.Stub], cache: MemoryQuoteCache? = nil
    ) -> (CardTraderClient, FakeTransport, FakeClock, FakeSleeper) {
        let transport = FakeTransport(stubs: stubs)
        let clock = FakeClock(Date(timeIntervalSince1970: 10_000))
        let sleeper = FakeSleeper(clock: clock)
        let client = CardTraderClient(
            transport: transport, clock: clock, sleeper: sleeper, quoteCache: cache
        )
        return (client, transport, clock, sleeper)
    }

    @Test
    func testValidateTokenSendsBearerHeaderAndNeverPutsTokenInURL() async throws {
        let (client, transport, _, _) = makeClient(stubs: [
            .init(status: 200, body: #"{"username":"mauro"}"#)
        ])
        let info = try await client.validateToken(token)
        #expect((info.username) == "mauro")
        let sent = try #require(transport.requests.first)
        #expect((sent.value(forHTTPHeaderField: "Authorization")) == "Bearer \(token)")
        #expect(!(sent.url?.absoluteString.contains(token) ?? true))
        #expect((sent.url?.path) == "/api/v2/info")
    }

    @Test
    func testUnauthorizedAndForbiddenAreDistinctHonestErrors() async {
        let (client401, _, _, _) = makeClient(stubs: [.init(status: 401, body: "{}")])
        do {
            _ = try await client401.validateToken(token)
            Issue.record(Comment(rawValue: "expected unauthorized"))
        } catch let error as CardTraderError {
            #expect(error == .unauthorized)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
        let (client403, _, _, _) = makeClient(stubs: [.init(status: 403, body: "{}")])
        do {
            _ = try await client403.validateToken(token)
            Issue.record(Comment(rawValue: "expected forbidden"))
        } catch let error as CardTraderError {
            #expect(error == .forbidden)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
    }

    @Test
    func testMarketplaceKeyedPayloadDecodesAndZeroMinimumWins() async throws {
        let body = """
        {"406815":[
          {"blueprint_id":406815,"price":{"cents":3000,"currency":"EUR"},
           "quantity":1,"properties_hash":{"condition":"Near Mint",
           "pokemon_language":"it"},
           "user":{"username":"cheap-non-zero","can_sell_via_hub":false}},
          {"blueprint_id":406815,"price":{"cents":4963,"currency":"EUR"},
           "quantity":2,"properties_hash":{"condition":"Near Mint",
           "pokemon_language":"it"},
           "user":{"username":"zero-seller","can_sell_via_hub":true}}
        ]}
        """
        let (client, transport, _, _) = makeClient(stubs: [.init(status: 200, body: body)])
        let quote = try await client.quote(request, token: token)
        #expect((quote.minimumZeroPriceEUR) == 49.63)
        #expect((quote.zeroOffers.first?.sellerUsername) == "zero-seller")
        let sent = try #require(transport.requests.first)
        #expect(sent.url?.absoluteString.contains("blueprint_id=406815") ?? false)
        #expect(sent.url?.absoluteString.contains("language=it") ?? false)
    }

    @Test
    func testMarketplaceFlatArrayPayloadDecodes() async throws {
        let body = """
        [{"price":{"cents":1000,"currency":"EUR"},"quantity":1,
          "properties_hash":{"condition":"near_mint"},
          "user":{"username":"a","can_sell_via_hub":true}}]
        """
        let (client, _, _, _) = makeClient(stubs: [.init(status: 200, body: body)])
        let quote = try await client.quote(request, token: token)
        #expect((quote.minimumZeroPriceEUR) == 10.0)
    }

    @Test
    func testRateLimitBacksOffThenSucceeds() async throws {
        let (client, transport, _, sleeper) = makeClient(stubs: [
            .init(status: 429, body: "{}", headers: ["Retry-After": "1"]),
            .init(status: 200, body: #"{"username":"mauro"}"#)
        ])
        _ = try await client.validateToken(token)
        #expect((transport.requests.count) == 2)
        #expect(sleeper.sleeps.contains(1))
    }

    @Test
    func testRateLimitGivesUpAfterBoundedRetries() async {
        let stub = FakeTransport.Stub(
            status: 429, body: "{}", headers: ["Retry-After": "1"]
        )
        let (client, transport, _, _) = makeClient(stubs: [stub, stub, stub, stub])
        do {
            _ = try await client.validateToken(token)
            Issue.record(Comment(rawValue: "expected rateLimited"))
        } catch let error as CardTraderError {
            #expect(error == .rateLimited(retryAfterSeconds: 1))
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
        #expect((transport.requests.count) == 3)
    }

    @Test
    func testLongRetryAfterIsReportedNotWaitedOut() async {
        let (client, transport, _, _) = makeClient(stubs: [
            .init(status: 429, body: "{}", headers: ["Retry-After": "120"])
        ])
        do {
            _ = try await client.validateToken(token)
            Issue.record(Comment(rawValue: "expected rateLimited"))
        } catch let error as CardTraderError {
            #expect(error == .rateLimited(retryAfterSeconds: 120))
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
        #expect((transport.requests.count) == 1)
    }

    @Test
    func testQuoteCacheServesWithinTTLAndRefetchesAfter() async throws {
        let cache = MemoryQuoteCache()
        let body = """
        [{"price":{"cents":1000,"currency":"EUR"},"quantity":1,
          "properties_hash":{"condition":"Near Mint"},
          "user":{"username":"a","can_sell_via_hub":true}}]
        """
        let (client, transport, clock, _) = makeClient(
            stubs: [.init(status: 200, body: body), .init(status: 200, body: body)],
            cache: cache
        )
        let first = try await client.quote(request, token: token)
        #expect(!(first.isFromDeviceCache))
        let second = try await client.quote(request, token: token)
        #expect(second.isFromDeviceCache)
        #expect((transport.requests.count) == 1)

        clock.advance(CardTraderClient.quoteCacheTTL + 1)
        let third = try await client.quote(request, token: token)
        #expect(!(third.isFromDeviceCache))
        #expect((transport.requests.count) == 2)
    }

    @Test
    func testMarketplaceRequestsAreThrottled() async throws {
        let body = "[]"
        let (client, _, _, sleeper) = makeClient(stubs: [
            .init(status: 200, body: body), .init(status: 200, body: body)
        ])
        _ = try await client.quote(request, token: token)
        let other = CardTraderQuoteRequest(
            blueprintID: 1, languageCode: "it", condition: .any, forceRefresh: true
        )
        _ = try await client.quote(other, token: token)
        #expect(sleeper.sleeps.contains { $0 >= CardTraderClient.marketplaceMinimumInterval - 0.001 })
    }

    @Test
    func testExpansionsAndBlueprintsDecode() async throws {
        let (client, _, _, _) = makeClient(stubs: [
            .init(
                status: 200,
                body: #"[{"id":7,"name":"151","code":"MEW","game_id":5}]"#
            ),
            .init(
                status: 200,
                body: #"[{"id":100,"name":"Gengar ex","expansion_id":7,"collector_number":"154","card_market_ids":[123,"895892",0,"invalid"],"tcg_player_id":"704864"}]"#
            )
        ])
        let expansions = try await client.expansions(token: token)
        #expect((expansions.first?.code) == "MEW")
        #expect(expansions.first?.gameID == 5)
        let blueprints = try await client.blueprints(expansionID: 7, token: token)
        #expect((blueprints.first?.collectorNumber) == "154")
        #expect(blueprints.first?.cardmarketIDs == [123, 895892])
        #expect(blueprints.first?.tcgPlayerID == 704864)
    }

    @Test
    func testEmptyTokenNeverSendsARequest() async {
        let (client, transport, _, _) = makeClient(stubs: [])
        do {
            _ = try await client.validateToken("  ")
            Issue.record(Comment(rawValue: "expected notConfigured"))
        } catch let error as CardTraderError {
            #expect(error == .notConfigured)
        } catch {
            Issue.record(Comment(rawValue: "unexpected error \(error)"))
        }
        #expect(transport.requests.isEmpty)
    }

    /// Reserve-before-sleep: with a sleeper that actually suspends,
    /// concurrent calls must queue behind each other's reserved slots
    /// (waits 0.06 then 0.12 from a fixed clock), not all compute the
    /// same 0.06 wait from the same last-request stamp and bunch.
    @Test
    func testConcurrentThrottleReservesSlotsBeforeSleeping() async throws {
        let transport = FakeTransport(stubs: [
            .init(status: 200, body: "{\"username\":\"a\"}"),
            .init(status: 200, body: "{\"username\":\"b\"}"),
            .init(status: 200, body: "{\"username\":\"c\"}")
        ])
        let clock = FakeClock(Date(timeIntervalSince1970: 20_000))
        let sleeper = YieldingSleeper()
        let client = CardTraderClient(
            transport: transport, clock: clock, sleeper: sleeper
        )
        let token = self.token
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<3 {
                group.addTask { _ = try await client.validateToken(token) }
            }
            try await group.waitForAll()
        }
        #expect((transport.requests.count) == 3)
        let sleeps = sleeper.sleeps.sorted()
        #expect((sleeps.count) == 2)
        #expect(isApproximatelyEqual(sleeps[0], CardTraderClient.minimumInterval, accuracy: 0.001))
        #expect(isApproximatelyEqual(sleeps[1], CardTraderClient.minimumInterval * 2, accuracy: 0.001))
    }
}

/// Sleeper that records waits and genuinely suspends (without moving
/// the fake clock), opening the actor-reentrancy window the throttle
/// reservation has to close.
private final class YieldingSleeper: CardTraderSleeper, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [TimeInterval] = []

    var sleeps: [TimeInterval] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func sleep(seconds: TimeInterval) async throws {
        lock.lock()
        recorded.append(seconds)
        lock.unlock()
        for _ in 0..<10 { await Task.yield() }
    }
}
