import Foundation
import PokeTrainerLabDomain
import XCTest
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
        let stub = lock.withLock {
            requests.append(request)
            return stubs.isEmpty ? Stub(status: 500, body: "{}") : stubs.removeFirst()
        }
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

final class CardTraderClientTests: XCTestCase {
    private let token = "test-jwt-token"
    private var request: CardTraderQuoteRequest {
        CardTraderQuoteRequest(
            blueprintID: 406815, languageCode: "it",
            condition: .nearMintOrBetter
        )
    }

    private struct Fixture {
        let client: CardTraderClient
        let transport: FakeTransport
        let clock: FakeClock
        let sleeper: FakeSleeper
    }

    private func makeClient(
        stubs: [FakeTransport.Stub], cache: MemoryQuoteCache? = nil
    ) -> Fixture {
        let transport = FakeTransport(stubs: stubs)
        let clock = FakeClock(Date(timeIntervalSince1970: 10_000))
        let sleeper = FakeSleeper(clock: clock)
        let client = CardTraderClient(
            transport: transport, clock: clock, sleeper: sleeper, quoteCache: cache
        )
        return Fixture(client: client, transport: transport, clock: clock, sleeper: sleeper)
    }

    func testValidateTokenSendsBearerHeaderAndNeverPutsTokenInURL() async throws {
        let fixture = makeClient(stubs: [
            .init(status: 200, body: #"{"username":"mauro"}"#)
        ])
        let client = fixture.client
        let transport = fixture.transport
        let info = try await client.validateToken(token)
        XCTAssertEqual(info.username, "mauro")
        let sent = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(
            sent.value(forHTTPHeaderField: "Authorization"), "Bearer \(token)"
        )
        XCTAssertFalse(sent.url?.absoluteString.contains(token) ?? true)
        XCTAssertEqual(sent.url?.path, "/api/v2/info")
    }

    func testUnauthorizedAndForbiddenAreDistinctHonestErrors() async {
        let client401 = makeClient(stubs: [.init(status: 401, body: "{}")]).client
        do {
            _ = try await client401.validateToken(token)
            XCTFail("expected unauthorized")
        } catch let error as CardTraderError {
            XCTAssertEqual(error, .unauthorized)
        } catch {
            XCTFail("unexpected error \(error)")
        }
        let client403 = makeClient(stubs: [.init(status: 403, body: "{}")]).client
        do {
            _ = try await client403.validateToken(token)
            XCTFail("expected forbidden")
        } catch let error as CardTraderError {
            XCTAssertEqual(error, .forbidden)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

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
        let fixture = makeClient(stubs: [.init(status: 200, body: body)])
        let client = fixture.client
        let transport = fixture.transport
        let quote = try await client.quote(request, token: token)
        XCTAssertEqual(quote.minimumZeroPriceEUR, 49.63)
        XCTAssertEqual(quote.zeroOffers.first?.sellerUsername, "zero-seller")
        let sent = try XCTUnwrap(transport.requests.first)
        XCTAssertTrue(sent.url?.absoluteString.contains("blueprint_id=406815") ?? false)
        XCTAssertTrue(sent.url?.absoluteString.contains("language=it") ?? false)
    }

    func testMarketplaceFlatArrayPayloadDecodes() async throws {
        let body = """
        [{"price":{"cents":1000,"currency":"EUR"},"quantity":1,
          "properties_hash":{"condition":"near_mint"},
          "user":{"username":"a","can_sell_via_hub":true}}]
        """
        let client = makeClient(stubs: [.init(status: 200, body: body)]).client
        let quote = try await client.quote(request, token: token)
        XCTAssertEqual(quote.minimumZeroPriceEUR, 10.0)
    }

    func testRateLimitBacksOffThenSucceeds() async throws {
        let fixture = makeClient(stubs: [
            .init(status: 429, body: "{}", headers: ["Retry-After": "1"]),
            .init(status: 200, body: #"{"username":"mauro"}"#)
        ])
        let client = fixture.client
        let transport = fixture.transport
        let sleeper = fixture.sleeper
        _ = try await client.validateToken(token)
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertTrue(sleeper.sleeps.contains(1))
    }

    func testRateLimitGivesUpAfterBoundedRetries() async {
        let stub = FakeTransport.Stub(
            status: 429, body: "{}", headers: ["Retry-After": "1"]
        )
        let fixture = makeClient(stubs: [stub, stub, stub, stub])
        let client = fixture.client
        let transport = fixture.transport
        do {
            _ = try await client.validateToken(token)
            XCTFail("expected rateLimited")
        } catch let error as CardTraderError {
            XCTAssertEqual(error, .rateLimited(retryAfterSeconds: 1))
        } catch {
            XCTFail("unexpected error \(error)")
        }
        XCTAssertEqual(transport.requests.count, 3)
    }

    func testLongRetryAfterIsReportedNotWaitedOut() async {
        let fixture = makeClient(stubs: [
            .init(status: 429, body: "{}", headers: ["Retry-After": "120"])
        ])
        let client = fixture.client
        let transport = fixture.transport
        do {
            _ = try await client.validateToken(token)
            XCTFail("expected rateLimited")
        } catch let error as CardTraderError {
            XCTAssertEqual(error, .rateLimited(retryAfterSeconds: 120))
        } catch {
            XCTFail("unexpected error \(error)")
        }
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testQuoteCacheServesWithinTTLAndRefetchesAfter() async throws {
        let cache = MemoryQuoteCache()
        let body = """
        [{"price":{"cents":1000,"currency":"EUR"},"quantity":1,
          "properties_hash":{"condition":"Near Mint"},
          "user":{"username":"a","can_sell_via_hub":true}}]
        """
        let fixture = makeClient(
            stubs: [.init(status: 200, body: body), .init(status: 200, body: body)],
            cache: cache
        )
        let client = fixture.client
        let transport = fixture.transport
        let clock = fixture.clock
        let first = try await client.quote(request, token: token)
        XCTAssertFalse(first.isFromDeviceCache)
        let second = try await client.quote(request, token: token)
        XCTAssertTrue(second.isFromDeviceCache)
        XCTAssertEqual(transport.requests.count, 1)

        clock.advance(CardTraderClient.quoteCacheTTL + 1)
        let third = try await client.quote(request, token: token)
        XCTAssertFalse(third.isFromDeviceCache)
        XCTAssertEqual(transport.requests.count, 2)
    }

    func testMarketplaceRequestsAreThrottled() async throws {
        let body = "[]"
        let fixture = makeClient(stubs: [
            .init(status: 200, body: body), .init(status: 200, body: body)
        ])
        let client = fixture.client
        let sleeper = fixture.sleeper
        _ = try await client.quote(request, token: token)
        let other = CardTraderQuoteRequest(
            blueprintID: 1, languageCode: "it", condition: .any, forceRefresh: true
        )
        _ = try await client.quote(other, token: token)
        XCTAssertTrue(
            sleeper.sleeps.contains { $0 >= CardTraderClient.marketplaceMinimumInterval - 0.001 }
        )
    }

    func testExpansionsAndBlueprintsDecode() async throws {
        let client = makeClient(stubs: [
            .init(status: 200, body: #"[{"id":99,"name":"Pokémon"},{"id":1,"name":"Magic"}]"#),
            .init(
                status: 200,
                body: #"[{"id":7,"name":"151","code":"MEW","game_id":99},{"id":6,"name":"Magic 151","game_id":1}]"#
            ),
            .init(
                status: 200,
                body: #"[{"id":100,"name":"Gengar ex","expansion_id":7,"collector_number":"154"}]"#
            )
        ]).client
        let expansions = try await client.expansions(token: token)
        XCTAssertEqual(expansions.map(\.code), ["MEW"])
        let blueprints = try await client.blueprints(expansionID: 7, token: token)
        XCTAssertEqual(blueprints.first?.collectorNumber, "154")
    }

    func testEmptyTokenNeverSendsARequest() async {
        let fixture = makeClient(stubs: [])
        let client = fixture.client
        let transport = fixture.transport
        do {
            _ = try await client.validateToken("  ")
            XCTFail("expected notConfigured")
        } catch let error as CardTraderError {
            XCTAssertEqual(error, .notConfigured)
        } catch {
            XCTFail("unexpected error \(error)")
        }
        XCTAssertTrue(transport.requests.isEmpty)
    }
}
