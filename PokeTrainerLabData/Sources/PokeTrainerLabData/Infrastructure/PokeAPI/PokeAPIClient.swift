import Foundation
import PokeTrainerLabDomain

/// HTTP boundary for the PokéAPI client, as a typed protocol so tests
/// inject a fake transport (no closure-parameterized logic, no live
/// network in tests).
public protocol PokeAPIHTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionPokeAPITransport: PokeAPIHTTPTransport {
    private let session: URLSession

    public init(session: URLSession? = nil) {
        // Ephemeral: the client owns caching (aggressive, persistent);
        // URLCache/cookies would only duplicate it with opaque eviction.
        self.session = session ?? BoundedHTTPDownload.ephemeralSession(
            timeoutForRequest: 15,
            timeoutForResource: 30
        )
    }

    /// `pokemon/{id}` payloads carry the full move list (hundreds of
    /// KB); 4 MB is generous and stops a broken endpoint exhausting
    /// memory. Streamed, same-host-HTTPS redirects only.
    public static let maximumResponseBytes = 4 * 1024 * 1024

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await BoundedHTTPDownload.data(
                session: session,
                request: request,
                maximumBytes: Self.maximumResponseBytes,
                redirectPolicy: .sameHostHTTPS
            )
        } catch is BoundedHTTPDownloadError {
            throw PokedexEnrichmentError.invalidResponse
        }
    }
}

/// Clock boundary so cache TTL and throttling are deterministic in tests.
public protocol PokeAPIClock: Sendable {
    func now() -> Date
}

public struct SystemPokeAPIClock: PokeAPIClock {
    public init() {}
    public func now() -> Date { Date() }
}

/// Sleep boundary for throttle spacing and 429 backoff.
public protocol PokeAPISleeper: Sendable {
    func sleep(seconds: TimeInterval) async throws
}

public struct TaskPokeAPISleeper: PokeAPISleeper {
    public init() {}
    public func sleep(seconds: TimeInterval) async throws {
        guard seconds > 0 else { return }
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

/// PokéAPI v2 client for Pokédex species enrichment.
///
/// - Free, no API key, no account. Base `https://pokeapi.co/api/v2`.
/// - On demand only: opening a species fetches that species, its
///   evolution chain and its varieties (capped) — never the whole dex.
/// - Fair use by construction, per PokéAPI's policy: every response is
///   cached persistently on device (fresh for 180 days, stale copy
///   served offline), requests are serialized through this actor with
///   a minimum spacing, and a descriptive User-Agent identifies the
///   app. HTTP 429 gets a bounded backoff honouring Retry-After.
/// - Artwork URLs come from the same `pokemon/{id}` payloads (no
///   extra API requests); the image bytes load only for rendered
///   cells through the shared disk image cache. List/evolution cells
///   derive the sprites-repo URL from the dex number instead of
///   fetching per cell (see `PokedexArtworkURLs` in Domain).
public actor PokeAPIClient: PokedexEnrichmentRepository {
    /// Species data changes at most per game generation.
    public static let cacheFreshness: TimeInterval = 180 * 24 * 60 * 60
    /// Minimum spacing between requests (~3/s at most, and only while
    /// opening an uncached species with several varieties).
    public static let minimumRequestInterval: TimeInterval = 0.35
    /// Cap on `pokemon/{id}` fetches per species (default first).
    /// Species with more varieties (Pikachu caps…) list the rest
    /// without types instead of firing dozens of requests.
    public static let maximumVarietyFetches = 12
    static let maximumRateLimitRetries = 2
    static let maximumRetryAfterWait: TimeInterval = 5
    static let userAgent =
        "PokeTrainerLab/1.0 (personal iOS app; +https://github.com/maurosabatino/PokeTrainerLab)"

    private let transport: any PokeAPIHTTPTransport
    private let cache: any PokeAPIResponseCaching
    private let clock: any PokeAPIClock
    private let sleeper: any PokeAPISleeper
    private let logger: AppLogger?

    /// Next reserved request slot; reserving before sleeping keeps
    /// concurrent enrichments spaced instead of bunching after a wait.
    private var nextRequestSlot: Date?

    public init(
        transport: any PokeAPIHTTPTransport = URLSessionPokeAPITransport(),
        cache: any PokeAPIResponseCaching,
        clock: any PokeAPIClock = SystemPokeAPIClock(),
        sleeper: any PokeAPISleeper = TaskPokeAPISleeper(),
        logger: AppLogger? = nil
    ) {
        self.transport = transport
        self.cache = cache
        self.clock = clock
        self.sleeper = sleeper
        self.logger = logger
    }

    public func enrichment(dexID: Int) async throws -> PokedexSpeciesEnrichment {
        guard dexID > 0 else { throw PokedexEnrichmentError.invalidDexID }
        let speciesData = try await resourceData(path: "pokemon-species/\(dexID)")
        let species: PokeAPISpeciesDTO
        do {
            species = try JSONDecoder().decode(PokeAPISpeciesDTO.self, from: speciesData)
        } catch {
            logger?.error("PokeAPIClient species decode failed for dex \(dexID): \(error)")
            throw PokedexEnrichmentError.invalidResponse
        }

        // Evolution chain and variety types enrich the page but are not
        // worth failing it over: a partial enrichment (names, genus,
        // description, generation) beats an error state.
        let chain = await evolutionChain(for: species)
        let pokemonByID = await varietyPokemon(for: species)

        return PokeAPIMapper.enrichment(
            species: species,
            pokemonByID: pokemonByID,
            evolutionChain: chain,
            fetchedAt: clock.now()
        )
    }

    private func evolutionChain(for species: PokeAPISpeciesDTO) async -> PokeAPIEvolutionChainDTO? {
        guard let chainID = species.evolutionChain?.resourceID else { return nil }
        do {
            let data = try await resourceData(path: "evolution-chain/\(chainID)")
            return try JSONDecoder().decode(PokeAPIEvolutionChainDTO.self, from: data)
        } catch {
            logger?.warning("PokeAPIClient evolution chain \(chainID) unavailable: \(error)")
            return nil
        }
    }

    private func varietyPokemon(for species: PokeAPISpeciesDTO) async -> [Int: PokeAPIPokemonDTO] {
        let varieties = (species.varieties ?? [])
            .sorted { $0.isDefault && !$1.isDefault }
            .prefix(Self.maximumVarietyFetches)
        var pokemonByID: [Int: PokeAPIPokemonDTO] = [:]
        for variety in varieties {
            guard let pokemonID = variety.pokemon.resourceID else { continue }
            do {
                let data = try await resourceData(path: "pokemon/\(pokemonID)")
                pokemonByID[pokemonID] = try JSONDecoder().decode(PokeAPIPokemonDTO.self, from: data)
            } catch {
                logger?.warning("PokeAPIClient pokemon \(pokemonID) unavailable: \(error)")
            }
        }
        return pokemonByID
    }

    /// Fresh cache first; network second; stale cache as the offline
    /// fallback when the network fails for any reason.
    private func resourceData(path: String) async throws -> Data {
        let key = path.replacingOccurrences(of: "/", with: "-")
        let cached = cache.cachedResponse(forKey: key)
        if let cached, clock.now().timeIntervalSince(cached.fetchedAt) < Self.cacheFreshness {
            return cached.data
        }
        do {
            let data = try await perform(path: path)
            cache.store(PokeAPICachedResponse(fetchedAt: clock.now(), data: data), forKey: key)
            return data
        } catch {
            if let cached {
                logger?.warning("PokeAPIClient serving stale cache for \(path): \(error)")
                return cached.data
            }
            throw error
        }
    }

    private func perform(path: String) async throws -> Data {
        var request = URLRequest(url: Self.url(path: path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        var attempt = 0
        while true {
            try await throttle()
            let data: Data
            let response: HTTPURLResponse
            do {
                (data, response) = try await transport.send(request)
            } catch let error as PokedexEnrichmentError {
                throw error
            } catch is CancellationError {
                throw PokedexEnrichmentError.cancelled
            } catch let error as URLError where error.code == .cancelled {
                throw PokedexEnrichmentError.cancelled
            } catch {
                logger?.error("PokeAPIClient transport failed for \(path): \(type(of: error))")
                throw PokedexEnrichmentError.network
            }
            switch response.statusCode {
            case 200...299:
                return data
            case 404:
                throw PokedexEnrichmentError.notFound
            case 429:
                let retryAfter = Self.retryAfterSeconds(response)
                attempt += 1
                guard attempt <= Self.maximumRateLimitRetries else {
                    throw PokedexEnrichmentError.rateLimited(retryAfterSeconds: retryAfter)
                }
                let wait = retryAfter.map(TimeInterval.init) ?? pow(2.0, Double(attempt))
                guard wait <= Self.maximumRetryAfterWait else {
                    throw PokedexEnrichmentError.rateLimited(retryAfterSeconds: retryAfter)
                }
                try await sleeper.sleep(seconds: wait)
            default:
                throw PokedexEnrichmentError.server(statusCode: response.statusCode)
            }
        }
    }

    private func throttle() async throws {
        let now = clock.now()
        let slot = max(now, nextRequestSlot ?? now)
        nextRequestSlot = slot.addingTimeInterval(Self.minimumRequestInterval)
        let wait = slot.timeIntervalSince(now)
        if wait > 0 {
            try await sleeper.sleep(seconds: wait)
        }
    }

    static func url(path: String) -> URL {
        // Path components are client-generated ("pokemon-species/6");
        // the fallback keeps this force-unwrap-free.
        URL(string: "https://pokeapi.co/api/v2/" + path)
            ?? URL(fileURLWithPath: "/")
    }

    static func retryAfterSeconds(_ response: HTTPURLResponse) -> Int? {
        guard let seconds = response.value(forHTTPHeaderField: "Retry-After")
            .flatMap({ Int($0.trimmingCharacters(in: .whitespaces)) }),
            seconds >= 0
        else { return nil }
        // Clamp: a hostile/broken header must not park the client (or
        // the UI countdown) for an unbounded time.
        return min(seconds, 3_600)
    }
}
