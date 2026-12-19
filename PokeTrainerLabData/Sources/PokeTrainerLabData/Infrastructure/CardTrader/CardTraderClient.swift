import Foundation
import PokeTrainerLabDomain

/// HTTP boundary for the CardTrader client, as a typed protocol so
/// tests inject a fake transport (no closure-parameterized logic, no
/// live network in tests).
public protocol CardTraderHTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionCardTraderTransport: CardTraderHTTPTransport {
    private let session: URLSession

    public init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse,
            newRequest _: URLRequest
        ) async -> URLRequest? {
            nil
        }
    }

    /// Blueprint exports for a full expansion are the largest payload;
    /// 16 MB is generous and stops a hostile/broken endpoint from
    /// exhausting memory. Checked on the downloaded data.
    public static let maximumResponseBytes = 16 * 1024 * 1024

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request, delegate: NoRedirects())
        guard let httpResponse = response as? HTTPURLResponse else {
            throw CardTraderError.invalidResponse
        }
        guard data.count <= Self.maximumResponseBytes else {
            throw CardTraderError.invalidResponse
        }
        return (data, httpResponse)
    }
}

/// Clock boundary so cache TTL and throttling are deterministic in tests.
public protocol CardTraderClock: Sendable {
    func now() -> Date
}

public struct SystemCardTraderClock: CardTraderClock {
    public init() {}
    public func now() -> Date { Date() }
}

/// Sleep boundary for throttle spacing and 429 backoff.
public protocol CardTraderSleeper: Sendable {
    func sleep(seconds: TimeInterval) async throws
}

public struct TaskCardTraderSleeper: CardTraderSleeper {
    public init() {}
    public func sleep(seconds: TimeInterval) async throws {
        guard seconds > 0 else { return }
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

/// CardTrader API v2 client (bring-your-own-token).
///
/// - Base: `https://api.cardtrader.com/api/v2`, token only in the
///   `Authorization: Bearer` header, never in a URL or a log line.
/// - Rate limits respected by construction: marketplace calls are
///   serialized through this actor with a minimum spacing well under
///   the documented 10/s marketplace and 200/10s total limits, quotes
///   are cached on device, and HTTP 429 gets a bounded backoff that
///   honours Retry-After when it is short enough to wait out.
/// - Marketplace data may be cached by CardTrader for up to 24 hours;
///   the quote's `fetchedAt` plus the UI disclaimer carry that honesty.
/// - No delivery times exist in this API and none are modelled.
public actor CardTraderClient: CardTraderProvider {
    /// On-device quote TTL. Shorter than CardTrader's own cache window
    /// so a user-started refresh can still pick up fresher data, long
    /// enough that browsing card details does not burn the rate limit.
    public static let quoteCacheTTL: TimeInterval = 6 * 60 * 60
    /// Minimum spacing between marketplace requests (limit: 10/s).
    public static let marketplaceMinimumInterval: TimeInterval = 0.2
    /// Minimum spacing between any two requests (limit: 200/10s).
    public static let minimumInterval: TimeInterval = 0.06
    static let maximumRateLimitRetries = 2
    static let maximumRetryAfterWait: TimeInterval = 5

    private let transport: any CardTraderHTTPTransport
    private let clock: any CardTraderClock
    private let sleeper: any CardTraderSleeper
    private let quoteCache: (any CardTraderQuoteCaching)?
    private let logger: AppLogger?
    private let buildQuote = BuildCardTraderQuoteUseCase()

    private var lastRequestAt: Date?
    private var lastMarketplaceRequestAt: Date?
    private var cachedExpansions: (fetchedAt: Date, expansions: [CardTraderExpansion])?
    private var cachedBlueprints: [Int: (fetchedAt: Date, blueprints: [CardTraderBlueprint])] = [:]

    /// Expansions/blueprints change rarely; a day of in-memory caching
    /// keeps mapping a deck's worth of cards to a handful of requests.
    private static let catalogCacheTTL: TimeInterval = 24 * 60 * 60

    public init(
        transport: any CardTraderHTTPTransport = URLSessionCardTraderTransport(),
        clock: any CardTraderClock = SystemCardTraderClock(),
        sleeper: any CardTraderSleeper = TaskCardTraderSleeper(),
        quoteCache: (any CardTraderQuoteCaching)? = nil,
        logger: AppLogger? = nil
    ) {
        self.transport = transport
        self.clock = clock
        self.sleeper = sleeper
        self.quoteCache = quoteCache
        self.logger = logger
    }

    public func validateToken(_ token: String) async throws -> CardTraderAccountInfo {
        let data = try await perform(path: "/info", query: [], token: token, marketplace: false)
        // A 200 already proves the token; the username is a nicety and
        // its absence (shape drift) must not fail validation.
        let info = try? JSONDecoder().decode(CardTraderInfoDTO.self, from: data)
        return CardTraderAccountInfo(username: info?.username)
    }

    public func quote(
        _ request: CardTraderQuoteRequest, token: String
    ) async throws -> CardTraderQuote {
        if !request.forceRefresh,
           let cached = quoteCache?.cachedQuote(forKey: request.cacheKey),
           clock.now().timeIntervalSince(cached.fetchedAt) < Self.quoteCacheTTL {
            return cached.markingDeviceCache()
        }
        let data = try await perform(
            path: "/marketplace/products",
            query: [
                URLQueryItem(name: "blueprint_id", value: String(request.blueprintID)),
                URLQueryItem(name: "language", value: request.languageCode)
            ],
            token: token, marketplace: true
        )
        let offers = try Self.decodeOffers(data, blueprintID: request.blueprintID)
        let quote = buildQuote.execute(
            request: request, offers: offers, fetchedAt: clock.now()
        )
        guard !Task.isCancelled else { throw CardTraderError.cancelled }
        quoteCache?.save(quote, forKey: request.cacheKey)
        return quote
    }

    public func expansions(token: String) async throws -> [CardTraderExpansion] {
        if let cached = cachedExpansions,
           clock.now().timeIntervalSince(cached.fetchedAt) < Self.catalogCacheTTL {
            return cached.expansions
        }
        let gameData = try await perform(path: "/games", query: [], token: token, marketplace: false)
        guard let games = try? JSONDecoder().decode([CardTraderGameDTO].self, from: gameData),
              let pokemon = games.first(where: { MatchCardTraderBlueprintUseCase.normalize($0.name) == "pokemon" })
        else { throw CardTraderError.invalidResponse }
        let data = try await perform(
            path: "/expansions", query: [], token: token, marketplace: false
        )
        let expansions = try Self.decodeExpansions(data, gameID: pokemon.id)
        cachedExpansions = (clock.now(), expansions)
        return expansions
    }

    public func blueprints(
        expansionID: Int, token: String
    ) async throws -> [CardTraderBlueprint] {
        if let cached = cachedBlueprints[expansionID],
           clock.now().timeIntervalSince(cached.fetchedAt) < Self.catalogCacheTTL {
            return cached.blueprints
        }
        let data = try await perform(
            path: "/blueprints/export",
            query: [URLQueryItem(name: "expansion_id", value: String(expansionID))],
            token: token, marketplace: false
        )
        let blueprints = try Self.decodeBlueprints(data, expansionID: expansionID)
        cachedBlueprints[expansionID] = (clock.now(), blueprints)
        return blueprints
    }

    // MARK: - Request pipeline

    private func perform(
        path: String, query: [URLQueryItem], token: String, marketplace: Bool
    ) async throws -> Data {
        let request = try Self.makeRequest(path: path, query: query, token: token)
        var attempt = 0
        while true {
            try await throttle(marketplace: marketplace)
            let data: Data
            let response: HTTPURLResponse
            do {
                (data, response) = try await transport.send(request)
            } catch let error as CardTraderError {
                throw error
            } catch is CancellationError {
                throw CardTraderError.cancelled
            } catch let error as URLError where error.code == .cancelled {
                throw CardTraderError.cancelled
            } catch {
                // The underlying error can embed the request; log only
                // its type, never headers or the token.
                logger?.error("CardTraderClient transport failed: \(type(of: error))")
                throw CardTraderError.network
            }
            switch response.statusCode {
            case 200...299:
                return data
            case 401:
                throw CardTraderError.unauthorized
            case 403:
                throw CardTraderError.forbidden
            case 429:
                let retryAfter = Self.retryAfterSeconds(response)
                attempt += 1
                guard attempt <= Self.maximumRateLimitRetries else {
                    throw CardTraderError.rateLimited(retryAfterSeconds: retryAfter)
                }
                let wait = retryAfter.map(TimeInterval.init)
                    ?? pow(2.0, Double(attempt))
                guard wait <= Self.maximumRetryAfterWait else {
                    // Too long to wait out in the UI: report honestly
                    // instead of spinning.
                    throw CardTraderError.rateLimited(retryAfterSeconds: retryAfter)
                }
                try await sleep(seconds: wait)
            default:
                throw CardTraderError.server(statusCode: response.statusCode)
            }
        }
    }

    private func throttle(marketplace: Bool) async throws {
        while true {
            guard !Task.isCancelled else { throw CardTraderError.cancelled }
            let now = clock.now()
            let nextRequest = lastRequestAt?.addingTimeInterval(Self.minimumInterval) ?? now
            let nextMarketplaceRequest = lastMarketplaceRequestAt?
                .addingTimeInterval(Self.marketplaceMinimumInterval) ?? now
            let earliest = marketplace ? max(nextRequest, nextMarketplaceRequest) : nextRequest
            if earliest <= now {
                lastRequestAt = now
                if marketplace { lastMarketplaceRequestAt = now }
                return
            }
            // The actor can admit another request while this one sleeps.
            // Recheck the deadline before entering the transport.
            try await sleep(seconds: earliest.timeIntervalSince(now))
        }
    }

    private func sleep(seconds: TimeInterval) async throws {
        do {
            try await sleeper.sleep(seconds: seconds)
        } catch is CancellationError {
            throw CardTraderError.cancelled
        }
    }

    static func retryAfterSeconds(_ response: HTTPURLResponse) -> Int? {
        guard let raw = response.value(forHTTPHeaderField: "Retry-After"),
              let seconds = Int(raw.trimmingCharacters(in: .whitespaces)),
              seconds >= 0 else { return nil }
        return seconds
    }

    static func makeRequest(
        path: String, query: [URLQueryItem], token: String
    ) throws -> URLRequest {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CardTraderError.notConfigured }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.cardtrader.com"
        components.path = "/api/v2" + path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw CardTraderError.invalidResponse }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "GET"
        request.setValue("Bearer \(trimmed)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 60
        return request
    }

    // MARK: - Decoding (internal for tests)

    /// Marketplace payloads arrive either as a flat array of products
    /// or as an object keyed by blueprint id; both shapes decode.
    static func decodeOffers(_ data: Data, blueprintID: Int) throws -> [CardTraderOffer] {
        let decoder = JSONDecoder()
        if let flat = try? decoder.decode([CardTraderProductDTO].self, from: data) {
            return flat.map { $0.offer(fallbackBlueprintID: blueprintID) }
        }
        if let keyed = try? decoder.decode(
            [String: [CardTraderProductDTO]].self, from: data
        ) {
            return keyed.flatMap { key, products in
                products.map { $0.offer(fallbackBlueprintID: Int(key) ?? blueprintID) }
            }
        }
        throw CardTraderError.invalidResponse
    }

    static func decodeExpansions(_ data: Data, gameID: Int) throws -> [CardTraderExpansion] {
        let decoder = JSONDecoder()
        if let flat = try? decoder.decode([CardTraderExpansionDTO].self, from: data) {
            return flat.filter { $0.gameID == gameID }.map(\.expansion)
        }
        if let wrapped = try? decoder.decode(CardTraderExpansionsDTO.self, from: data) {
            return wrapped.expansions.filter { $0.gameID == gameID }.map(\.expansion)
        }
        throw CardTraderError.invalidResponse
    }

    static func decodeBlueprints(
        _ data: Data, expansionID: Int
    ) throws -> [CardTraderBlueprint] {
        let decoder = JSONDecoder()
        if let flat = try? decoder.decode([CardTraderBlueprintDTO].self, from: data) {
            return flat.map { $0.blueprint(fallbackExpansionID: expansionID) }
        }
        if let wrapped = try? decoder.decode(CardTraderBlueprintsDTO.self, from: data) {
            return wrapped.blueprints.map {
                $0.blueprint(fallbackExpansionID: expansionID)
            }
        }
        throw CardTraderError.invalidResponse
    }
}
