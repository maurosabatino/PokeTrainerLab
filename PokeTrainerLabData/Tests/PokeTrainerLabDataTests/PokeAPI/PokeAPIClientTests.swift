import Foundation
import PokeTrainerLabDomain
import XCTest
@testable import PokeTrainerLabData

/// Scripted transport keyed by URL path: no live network, and every
/// request is recorded so caching/throttling/User-Agent are assertable.
private final class FakeTransport: PokeAPIHTTPTransport, @unchecked Sendable {
    struct Stub {
        let status: Int
        let body: String
        var headers: [String: String] = [:]
    }

    private let lock = NSLock()
    private var stubsByPath: [String: [Stub]]
    private(set) var requests: [URLRequest] = []

    init(stubsByPath: [String: [Stub]]) {
        self.stubsByPath = stubsByPath
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.lock()
        requests.append(request)
        let path = request.url?.path ?? ""
        var queue = stubsByPath[path] ?? []
        let stub = queue.isEmpty ? Stub(status: 500, body: "{}") : queue.removeFirst()
        stubsByPath[path] = queue
        lock.unlock()
        guard let response = HTTPURLResponse(
            url: request.url ?? URL(fileURLWithPath: "/"),
            statusCode: stub.status,
            httpVersion: nil,
            headerFields: stub.headers
        ) else {
            throw PokedexEnrichmentError.invalidResponse
        }
        return (Data(stub.body.utf8), response)
    }
}

private final class FakeClock: PokeAPIClock, @unchecked Sendable {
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

private final class FakeSleeper: PokeAPISleeper, @unchecked Sendable {
    private let clock: FakeClock
    private(set) var sleeps: [TimeInterval] = []

    init(clock: FakeClock) { self.clock = clock }

    func sleep(seconds: TimeInterval) async throws {
        sleeps.append(seconds)
        clock.advance(seconds)
    }
}

/// Trimmed PokéAPI payloads for Charizard (#6, chain 2, Mega X/Y).
private enum Fixture {
    static let species = """
    {
      "id": 6,
      "name": "charizard",
      "names": [
        {"name": "Charizard", "language": {"name": "en", "url": "https://pokeapi.co/api/v2/language/9/"}},
        {"name": "Dracaufeu", "language": {"name": "fr", "url": "https://pokeapi.co/api/v2/language/5/"}}
      ],
      "genera": [
        {"genus": "Flame Pokémon", "language": {"name": "en", "url": "https://pokeapi.co/api/v2/language/9/"}},
        {"genus": "Pokémon Fiamma", "language": {"name": "it", "url": "https://pokeapi.co/api/v2/language/8/"}}
      ],
      "flavor_text_entries": [
        {"flavor_text": "Old entry.\\nWith break.", "language": {"name": "en", "url": "https://pokeapi.co/api/v2/language/9/"}},
        {"flavor_text": "Sputa fuoco\\u000cda vero.", "language": {"name": "it", "url": "https://pokeapi.co/api/v2/language/8/"}},
        {"flavor_text": "Latest entry.", "language": {"name": "en", "url": "https://pokeapi.co/api/v2/language/9/"}}
      ],
      "generation": {"name": "generation-i", "url": "https://pokeapi.co/api/v2/generation/1/"},
      "evolution_chain": {"url": "https://pokeapi.co/api/v2/evolution-chain/2/"},
      "varieties": [
        {"is_default": true, "pokemon": {"name": "charizard", "url": "https://pokeapi.co/api/v2/pokemon/6/"}},
        {"is_default": false, "pokemon": {"name": "charizard-mega-x", "url": "https://pokeapi.co/api/v2/pokemon/10034/"}},
        {"is_default": false, "pokemon": {"name": "charizard-mega-y", "url": "https://pokeapi.co/api/v2/pokemon/10035/"}}
      ]
    }
    """

    static let chain = """
    {
      "id": 2,
      "chain": {
        "species": {"name": "charmander", "url": "https://pokeapi.co/api/v2/pokemon-species/4/"},
        "evolves_to": [{
          "species": {"name": "charmeleon", "url": "https://pokeapi.co/api/v2/pokemon-species/5/"},
          "evolves_to": [{
            "species": {"name": "charizard", "url": "https://pokeapi.co/api/v2/pokemon-species/6/"},
            "evolves_to": []
          }]
        }]
      }
    }
    """

    static func pokemon(id: Int, name: String, types: [String]) -> String {
        let slots = types.enumerated().map { index, type in
            "{\"slot\": \(index + 1), \"type\": {\"name\": \"\(type)\", \"url\": \"https://pokeapi.co/api/v2/type/1/\"}}"
        }.joined(separator: ",")
        // Charizard measures/stats; artwork URLs follow the sprites-repo
        // pattern PokéAPI declares in sprites.other.official-artwork.
        let stats = [
            ("hp", 78), ("attack", 84), ("defense", 78),
            ("special-attack", 109), ("special-defense", 85), ("speed", 100)
        ].map { name, value in
            "{\"base_stat\": \(value), \"stat\": {\"name\": \"\(name)\", "
                + "\"url\": \"https://pokeapi.co/api/v2/stat/1/\"}}"
        }.joined(separator: ",")
        let sprites = "\"sprites\": {\"front_default\": \"https://raw.githubusercontent.com"
            + "/PokeAPI/sprites/master/sprites/pokemon/\(id).png\", \"other\": "
            + "{\"official-artwork\": {\"front_default\": \"https://raw.githubusercontent.com"
            + "/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/\(id).png\"}}}"

        return "{\"id\": \(id), \"name\": \"\(name)\", \"types\": [\(slots)], "
            + "\"height\": 17, \"weight\": 905, \"stats\": [\(stats)], \(sprites)}"
    }

    static func stubs() -> [String: [FakeTransport.Stub]] {
        [
            "/api/v2/pokemon-species/6": [FakeTransport.Stub(status: 200, body: species)],
            "/api/v2/evolution-chain/2": [FakeTransport.Stub(status: 200, body: chain)],
            "/api/v2/pokemon/6": [
                FakeTransport.Stub(status: 200, body: pokemon(id: 6, name: "charizard", types: ["fire", "flying"]))
            ],
            "/api/v2/pokemon/10034": [
                FakeTransport.Stub(
                    status: 200,
                    body: pokemon(id: 10034, name: "charizard-mega-x", types: ["fire", "dragon"])
                )
            ],
            "/api/v2/pokemon/10035": [
                FakeTransport.Stub(
                    status: 200,
                    body: pokemon(id: 10035, name: "charizard-mega-y", types: ["fire", "flying"])
                )
            ]
        ]
    }
}

final class PokeAPIClientTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeClient(
        transport: FakeTransport,
        cache: any PokeAPIResponseCaching = InMemoryPokeAPIResponseCache(),
        clock: FakeClock? = nil
    ) -> (client: PokeAPIClient, clock: FakeClock, sleeper: FakeSleeper) {
        let clock = clock ?? FakeClock(start)
        let sleeper = FakeSleeper(clock: clock)
        let client = PokeAPIClient(transport: transport, cache: cache, clock: clock, sleeper: sleeper)
        return (client, clock, sleeper)
    }

    func test_enrichment_decodesSpeciesChainAndVarieties() async throws {
        let transport = FakeTransport(stubsByPath: Fixture.stubs())
        let (client, _, _) = makeClient(transport: transport)

        let enrichment = try await client.enrichment(dexID: 6)

        XCTAssertEqual(enrichment.dexID, 6)
        XCTAssertEqual(enrichment.slug, "charizard")
        XCTAssertEqual(enrichment.localizedName(languageCode: "fr")?.text, "Dracaufeu")
        XCTAssertEqual(enrichment.genus(languageCode: "it")?.text, "Pokémon Fiamma")
        XCTAssertEqual(enrichment.generation, 1)
        XCTAssertEqual(enrichment.types, ["fire", "flying"])
        // Latest English entry wins; Italian form feed becomes a space.
        XCTAssertEqual(enrichment.flavorText(languageCode: "en")?.text, "Latest entry.")
        XCTAssertEqual(enrichment.flavorText(languageCode: "it")?.text, "Sputa fuoco da vero.")
        XCTAssertEqual(enrichment.varieties.map(\.slug), ["charizard", "charizard-mega-x", "charizard-mega-y"])
        XCTAssertEqual(enrichment.varieties[1].types, ["fire", "dragon"])
        // Artwork/height/weight/base stats from pokemon/{id}.
        XCTAssertEqual(enrichment.primaryType, "fire")
        XCTAssertEqual(
            enrichment.artwork.officialArtworkURL?.absoluteString,
            "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/official-artwork/6.png"
        )
        XCTAssertEqual(
            enrichment.artwork.frontSpriteURL?.absoluteString,
            "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/6.png"
        )
        XCTAssertEqual(enrichment.heightMeters, 1.7)
        XCTAssertEqual(enrichment.weightKilograms, 90.5)
        XCTAssertEqual(
            enrichment.baseStats.map(\.slug),
            ["hp", "attack", "defense", "special-attack", "special-defense", "speed"]
        )
        XCTAssertEqual(enrichment.baseStats.map(\.value), [78, 84, 78, 109, 85, 100])
        XCTAssertEqual(enrichment.baseStatTotal, 534)
        XCTAssertEqual(enrichment.varieties[1].displayLabel(speciesSlug: "charizard"), "Mega X")
        XCTAssertEqual(
            enrichment.evolutionChain?.stages.map { $0.map(\.dexID) },
            [[4], [5], [6]]
        )
        // One species + one chain + three varieties, all identified.
        XCTAssertEqual(transport.requests.count, 5)
        for request in transport.requests {
            XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), PokeAPIClient.userAgent)
            XCTAssertEqual(request.url?.host, "pokeapi.co")
        }
    }

    func test_enrichment_secondCallServedFromCacheWithoutNetwork() async throws {
        let transport = FakeTransport(stubsByPath: Fixture.stubs())
        let (client, _, _) = makeClient(transport: transport)

        _ = try await client.enrichment(dexID: 6)
        let requestCount = transport.requests.count
        let second = try await client.enrichment(dexID: 6)

        XCTAssertEqual(second.slug, "charizard")
        XCTAssertEqual(transport.requests.count, requestCount)
    }

    func test_enrichment_staleCacheServedWhenOffline() async throws {
        let cache = InMemoryPokeAPIResponseCache()
        let clock = FakeClock(start)
        let online = FakeTransport(stubsByPath: Fixture.stubs())
        let (client, _, _) = makeClient(transport: online, cache: cache, clock: clock)
        _ = try await client.enrichment(dexID: 6)

        // Past the freshness window and now offline (500s): the stale
        // copy must be served instead of failing the detail page.
        clock.advance(PokeAPIClient.cacheFreshness + 1)
        let offline = FakeTransport(stubsByPath: [:])
        let (offlineClient, _, _) = makeClient(transport: offline, cache: cache, clock: clock)
        let enrichment = try await offlineClient.enrichment(dexID: 6)
        XCTAssertEqual(enrichment.slug, "charizard")
        XCTAssertEqual(enrichment.evolutionChain?.stages.count, 3)
    }

    func test_enrichment_offlineWithoutCacheThrowsNetworkOrServer() async {
        let transport = FakeTransport(stubsByPath: [:])
        let (client, _, _) = makeClient(transport: transport)
        do {
            _ = try await client.enrichment(dexID: 6)
            XCTFail("expected throw")
        } catch let error as PokedexEnrichmentError {
            XCTAssertEqual(error, .server(statusCode: 500))
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func test_enrichment_unknownDexIDThrowsNotFound() async {
        let transport = FakeTransport(stubsByPath: [
            "/api/v2/pokemon-species/99999": [FakeTransport.Stub(status: 404, body: "Not Found")]
        ])
        let (client, _, _) = makeClient(transport: transport)
        do {
            _ = try await client.enrichment(dexID: 99999)
            XCTFail("expected throw")
        } catch let error as PokedexEnrichmentError {
            XCTAssertEqual(error, .notFound)
        } catch {
            XCTFail("unexpected error \(error)")
        }
    }

    func test_enrichment_invalidDexIDThrowsWithoutNetwork() async {
        let transport = FakeTransport(stubsByPath: [:])
        let (client, _, _) = makeClient(transport: transport)
        do {
            _ = try await client.enrichment(dexID: 0)
            XCTFail("expected throw")
        } catch let error as PokedexEnrichmentError {
            XCTAssertEqual(error, .invalidDexID)
        } catch {
            XCTFail("unexpected error \(error)")
        }
        XCTAssertTrue(transport.requests.isEmpty)
    }

    func test_enrichment_requestsAreSpacedByThrottle() async throws {
        let transport = FakeTransport(stubsByPath: Fixture.stubs())
        let (client, _, sleeper) = makeClient(transport: transport)

        _ = try await client.enrichment(dexID: 6)

        // 5 requests: first immediate, the other four spaced.
        XCTAssertEqual(sleeper.sleeps.count, 4)
        for sleep in sleeper.sleeps {
            XCTAssertEqual(sleep, PokeAPIClient.minimumRequestInterval, accuracy: 0.001)
        }
    }

    func test_enrichment_rateLimitedRetriesAfterRetryAfter() async throws {
        var stubs = Fixture.stubs()
        stubs["/api/v2/pokemon-species/6"] = [
            FakeTransport.Stub(status: 429, body: "{}", headers: ["Retry-After": "2"]),
            FakeTransport.Stub(status: 200, body: Fixture.species)
        ]
        let transport = FakeTransport(stubsByPath: stubs)
        let (client, _, sleeper) = makeClient(transport: transport)

        let enrichment = try await client.enrichment(dexID: 6)

        XCTAssertEqual(enrichment.slug, "charizard")
        XCTAssertTrue(sleeper.sleeps.contains(2))
    }

    func test_enrichment_chainFailureStillReturnsSpeciesData() async throws {
        var stubs = Fixture.stubs()
        stubs["/api/v2/evolution-chain/2"] = [FakeTransport.Stub(status: 500, body: "{}")]
        let transport = FakeTransport(stubsByPath: stubs)
        let (client, _, _) = makeClient(transport: transport)

        let enrichment = try await client.enrichment(dexID: 6)

        XCTAssertEqual(enrichment.slug, "charizard")
        XCTAssertNil(enrichment.evolutionChain)
        XCTAssertEqual(enrichment.types, ["fire", "flying"])
    }

    func test_enrichment_nullArtworkAndDuplicateStatsDegradeHonestly() async throws {
        var stubs = Fixture.stubs()
        // Official artwork null, sprite over plain http (rejected),
        // stats out of order with a duplicate hp: first hp wins.
        let body = """
        {"id": 6, "name": "charizard", "height": 0, "weight": -1,
         "types": [{"slot": 1, "type": {"name": "fire", "url": "https://pokeapi.co/api/v2/type/10/"}}],
         "stats": [
           {"base_stat": 100, "stat": {"name": "speed", "url": "https://pokeapi.co/api/v2/stat/6/"}},
           {"base_stat": 78, "stat": {"name": "hp", "url": "https://pokeapi.co/api/v2/stat/1/"}},
           {"base_stat": 999, "stat": {"name": "hp", "url": "https://pokeapi.co/api/v2/stat/1/"}}
         ],
         "sprites": {"front_default": "http://example.com/6.png",
                     "other": {"official-artwork": {"front_default": null}}}}
        """
        stubs["/api/v2/pokemon/6"] = [FakeTransport.Stub(status: 200, body: body)]
        let transport = FakeTransport(stubsByPath: stubs)
        let (client, _, _) = makeClient(transport: transport)

        let enrichment = try await client.enrichment(dexID: 6)

        // Declared artwork is empty; display falls back to derived URLs.
        XCTAssertEqual(enrichment.defaultVariety?.artwork?.isEmpty, true)
        XCTAssertEqual(
            enrichment.artwork.officialArtworkURL,
            PokedexArtworkURLs.officialArtwork(pokemonID: 6)
        )
        XCTAssertNil(enrichment.heightMeters)
        XCTAssertNil(enrichment.weightKilograms)
        XCTAssertEqual(enrichment.baseStats.map(\.slug), ["hp", "speed"])
        XCTAssertEqual(enrichment.baseStatTotal, 178)
    }

    func test_fileCache_roundTripsAndRejectsPathEscapingKeys() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("pokeapi-cache-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = try FilePokeAPIResponseCache(directory: directory)
        let response = PokeAPICachedResponse(fetchedAt: start, data: Data("{}".utf8))

        cache.store(response, forKey: "pokemon-species-6")
        XCTAssertEqual(cache.cachedResponse(forKey: "pokemon-species-6")?.data, response.data)

        cache.store(response, forKey: "../escape")
        XCTAssertNil(cache.cachedResponse(forKey: "../escape"))
        XCTAssertNil(cache.cachedResponse(forKey: "pokemon-species-25"))
    }
}
