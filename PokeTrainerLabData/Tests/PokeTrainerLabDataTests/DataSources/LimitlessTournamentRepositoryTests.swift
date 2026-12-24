import Foundation
import Testing
@testable import PokeTrainerLabData

@Suite(.serialized)
final class LimitlessTournamentRepositoryTests {
    @Test
    func testPublicAPIMapsStandingsAndPreservesCollectorNumbers() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LimitlessFixtureProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let repository = LimitlessTournamentRepository(session: session)
        let page = try await repository.tournaments(format: .standard, page: 1)
        #expect(!(page.hasMore))
        let event = try #require(page.events.first)
        #expect((event.players) == 3)
        let standings = try await repository.standings(tournamentID: event.id)
        #expect((standings.map(\.placing)) == [1, 2, nil])
        #expect((standings[0].decklist.map(\.collectorNumber)) == ["001", "086"])
        #expect((standings[0].decklist.map(\.section)) == [.pokemon, .energy])
        #expect((standings[0].record?.wins) == 4)
        #expect(standings[1].decklist.isEmpty)
    }

    @Test
    func testExpandedAndGLCQueriesFilterMismatchedFormats() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LimitlessFixtureProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let repository = LimitlessTournamentRepository(session: session)
        let expanded = try await repository.tournaments(format: .expanded, page: 1)
        #expect((expanded.events.map(\.name)) == ["Expanded event"])
        #expect((expanded.events.first?.format) == .expanded)
        let glc = try await repository.tournaments(format: .gymLeaderChallenge, page: 1)
        #expect((glc.events.map(\.format)) == [.gymLeaderChallenge])
        // Cached per format: the Standard page is a different entry.
        let standard = try await repository.tournaments(format: .standard, page: 1)
        #expect((standard.events.first?.format) == .standard)
    }

    @Test
    func testRateLimitStopsAdditionalRequestsUntilRetryWindow() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LimitlessFixtureProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let repository = LimitlessTournamentRepository(session: session)
        for page in [3, 1] {
            do {
                _ = try await repository.tournaments(format: .standard, page: page)
                Issue.record(Comment(rawValue: "Expected the rate limit to apply"))
            } catch LimitlessTournamentRepository.APIError.rateLimited {
                continue
            }
        }
    }
}

private final class LimitlessFixtureProtocol: URLProtocol, @unchecked Sendable {
    private static let tournamentID = "6b2167220b0fde77631deb1e"

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let status: Int
        let body: String
        switch (url.path, url.query) {
        case ("/api/tournaments", "game=PTCG&format=STANDARD&limit=50&page=1"):
            status = 200
            body = """
            [{"id":"\(Self.tournamentID)","game":"PTCG","format":"STANDARD",
            "name":"Test event","date":"2026-12-16T00:00:00.000Z","players":3}]
            """
        case ("/api/tournaments/\(Self.tournamentID)/standings", _):
            status = 200
            body = """
            [
              {"player":"unranked","name":"Unranked","placing":null},
              {"player":"second","name":"Second","placing":2,"record":{"wins":3,"losses":1,"ties":0}},
              {"player":"first","name":"First","placing":1,"record":{"wins":4,"losses":0,"ties":0},
               "deck":{"id":"example","name":"Example"},"decklist":{
                 "pokemon":[{"count":4,"set":"EXA","number":"001","name":"Example ex"}],
                 "energy":[{"count":2,"set":"EXA","number":"086","name":"Example Energy"}]
               }},
              {"player":"first","name":"First","placing":3}
            ]
            """
        case ("/api/tournaments", "game=PTCG&format=EXPANDED&limit=50&page=1"):
            status = 200
            body = """
            [{"id":"\(Self.tournamentID)","game":"PTCG","format":"EXPANDED",
            "name":"Expanded event","date":"2026-12-16T00:00:00.000Z","players":9},
            {"id":"\(Self.tournamentID)","game":"PTCG","format":"STANDARD",
            "name":"Wrong format","date":"2026-12-16T00:00:00.000Z","players":9}]
            """
        case ("/api/tournaments", "game=PTCG&format=GLC&limit=50&page=1"):
            status = 200
            body = """
            [{"id":"\(Self.tournamentID)","game":"PTCG","format":"GLC",
            "name":"GLC event","date":"2026-12-16T00:00:00.000Z","players":5}]
            """
        case ("/api/tournaments", "game=PTCG&format=STANDARD&limit=50&page=3"):
            status = 429
            body = "{}"
        default:
            status = 404
            body = "{}"
        }
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
