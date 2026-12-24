import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

@Suite(.serialized)
final class TCGDexEndpointBuilderTests {
    private let english = CardLanguage.english

    @Test
    func test_setsListURL_doesNotApplyPocketFilter() throws {
        let builder = TCGDexEndpointBuilder(baseURL: try #require(URL(string: "https://api.tcgdex.net/v2")))

        let url = try #require(builder.setsListURL(language: english))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect((components.path) == "/v2/en/sets")
        #expect((components.queryItems) == nil)
    }

    @Test
    func test_seriesListURL_excludesPocketSets() throws {
        let builder = TCGDexEndpointBuilder(baseURL: try #require(URL(string: "https://api.tcgdex.net/v2")))

        let url = try #require(builder.seriesListURL(language: english))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect((components.path) == "/v2/en/series")
        #expect((components.queryItems) == [URLQueryItem(name: "id", value: "not:tcgp")])
    }

    @Test
    func test_seriesDetailURL_buildsSeriesDetailPath() throws {
        let builder = TCGDexEndpointBuilder(baseURL: try #require(URL(string: "https://api.tcgdex.net/v2")))

        let url = try #require(builder.seriesDetailURL(language: english, seriesID: "me"))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect((components.path) == "/v2/en/series/me")
        #expect((components.queryItems) == nil)
    }

    @Test
    func test_fetchSeries_usesFilteredSeriesListThenSeriesDetail() async throws {
        let httpClient = TCGDexHTTPSpy(responses: [
            "/v2/en/series?id=not:tcgp": #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            "/v2/en/series/sv": Self.seriesDetailJSON
        ])
        let dataSource = TCGDexCardDataSource(httpClient: httpClient)

        let outcome = try await dataSource.fetchSeries(language: english)

        #expect((outcome.value.first?.id) == "sv")
        #expect((outcome.value.first?.numberOfSet) == 1)
        #expect(!(outcome.isPartial))
        #expect(outcome.isComplete)
        #expect((httpClient.requestedURLs.map(\.pathAndQuery)) == ["/v2/en/series?id=not:tcgp", "/v2/en/series/sv"])
    }

    @Test
    func test_syncMetadata_usesHierarchicalSeriesSetsAndDoesNotPersistPocketSets() async throws {
        let httpClient = TCGDexHTTPSpy(responses: [
            "/v2/en/series?id=not:tcgp": #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            "/v2/en/series/sv": Self.seriesDetailJSON,
            "/v2/en/sets/sv01": Self.setDetailJSON
        ])
        let database = try AppDatabase.inMemory()
        let dataSource = TCGDexCardDataSource(httpClient: httpClient)
        let orchestrator = SyncOrchestrator(dataSource: dataSource, database: database)

        let result = await orchestrator.syncMetadata(languages: [english])
        let series = try await database.seriesRepository.all()
        let sets = try await database.cardSetRepository.sets(language: english)

        #expect(!(result.hasFailures))
        #expect(!(result.isPartial))
        #expect(result.isComplete)
        #expect((series.map(\.id)) == ["sv"])
        #expect((sets.map(\.seriesID)) == ["sv"])
        #expect(!(sets.contains { $0.seriesID == "tcgp" }))
        #expect(!(httpClient.requestedURLs.map(\.pathAndQuery).contains("/v2/en/sets")))
    }

    @Test
    func test_detailFailuresAreAggregatedIntoCoverageAndSyncResult() async throws {
        // "me" series detail and the "sv01" set detail have no stub response,
        // so both detail requests fail and must be reported, not dropped.
        let httpClient = TCGDexHTTPSpy(responses: [
            "/v2/en/series?id=not:tcgp": #"[{"id":"sv","name":"Scarlet & Violet"},{"id":"me","name":"Mega"}]"#,
            "/v2/en/series/sv": Self.seriesDetailJSON
        ])
        let dataSource = TCGDexCardDataSource(httpClient: httpClient)

        let seriesOutcome = try await dataSource.fetchSeries(language: english)
        #expect((seriesOutcome.value.count) == 2)
        #expect(seriesOutcome.isPartial)
        #expect(!(seriesOutcome.isComplete))
        let seriesCoverage = try #require(seriesOutcome.coverage.first { $0.scope == .series })
        #expect((seriesCoverage.expectedCount) == 2)
        #expect((seriesCoverage.obtainedCount) == 1)
        #expect((seriesCoverage.failures.map(\.itemID)) == ["me"])

        let database = try AppDatabase.inMemory()
        let orchestrator = SyncOrchestrator(dataSource: dataSource, database: database)
        let result = await orchestrator.syncMetadata(languages: [english])

        #expect(result.isPartial)
        #expect(!(result.isComplete))
        #expect(result.hasFailures)
        #expect((result.setsUpserted) == 1, Comment(rawValue: "fallback set row is persisted but not complete"))
        #expect(Set(result.failures.map(\.stage)) == [.series, .sets])
        #expect(Set(result.detailFailures.map(\.itemID)) == ["me", "sv01"])
        let setsCoverage = try #require(result.coverage.first { $0.scope == .sets })
        #expect((setsCoverage.expectedCount) == 1)
        #expect((setsCoverage.obtainedCount) == 0)
    }

    private static let seriesDetailJSON = """
    { "id":"sv", "name":"Scarlet & Violet",
      "sets":[{"id":"sv01","name":"Scarlet & Violet","cardCount":{"total":198}}] }
    """

    private static let setDetailJSON = """
    { "id":"sv01", "name":"Scarlet & Violet", "abbreviation":{"official":"SVI"},
      "cardCount":{"total":198,"official":198}, "serie":{"id":"sv","name":"Scarlet & Violet"} }
    """
}

private final class TCGDexHTTPSpy: HTTPDataClient, @unchecked Sendable {
    private let responses: [String: String]
    private let lock = NSLock()
    private var urls: [URL] = []

    init(responses: [String: String]) {
        self.responses = responses
    }

    var requestedURLs: [URL] {
        lock.withLock { urls }
    }

    func data(from url: URL) async throws -> Data {
        lock.withLock { urls.append(url) }
        guard let response = responses[url.pathAndQuery],
              let data = response.data(using: .utf8)
        else {
            throw CardDataSourceError.malformedResponse(detail: "Missing stub for \(url.pathAndQuery)")
        }
        return data
    }
}

private extension NSLock {
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}

private extension URL {
    var pathAndQuery: String {
        var value = path
        if let query { value += "?\(query)" }
        return value
    }
}
