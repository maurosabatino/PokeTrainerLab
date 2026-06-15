import XCTest
@testable import PokeTrainerLab

// MARK: - Mock HTTP client

private final class URLMapMockHTTPClient: HTTPDataClient, @unchecked Sendable {
    var responses: [String: Data] = [:]

    func data(from url: URL) async throws -> Data {
        guard let data = responses[url.absoluteString] else {
            throw URLError(.badURL)
        }
        return data
    }
}

// MARK: - Tests

final class DynamicSetCatalogBuilderTests: XCTestCase {

    private let malieIndexURL = "https://cdn.malie.io/file/malie-io/tcgl/export/index.json"
    private let tcgDexSeriesListURL = "https://api.tcgdex.net/v2/en/series"
    private let tcgDexSetsListURL = "https://api.tcgdex.net/v2/en/sets"

    private func tcgDexSeriesDetailURL(_ id: String) -> String {
        "https://api.tcgdex.net/v2/en/series/\(id)"
    }

    private func makeBuilder(
        malieIndexJSON: String,
        seriesListJSON: String,
        seriesDetailByID: [String: String],
        setsListJSON: String = "[]"
    ) -> DynamicSetCatalogBuilder {
        let httpClient = URLMapMockHTTPClient()
        httpClient.responses[malieIndexURL] = malieIndexJSON.data(using: .utf8) ?? Data()
        httpClient.responses[tcgDexSeriesListURL] = seriesListJSON.data(using: .utf8) ?? Data()
        httpClient.responses[tcgDexSetsListURL] = setsListJSON.data(using: .utf8) ?? Data()
        for (id, json) in seriesDetailByID {
            httpClient.responses[tcgDexSeriesDetailURL(id)] = json.data(using: .utf8) ?? Data()
        }

        let malieEndpointBuilder = MalieEndpointBuilder()
        return DynamicSetCatalogBuilder(
            malieSetIndexLoader: MalieRemoteSetIndexLoader(
                endpointBuilder: malieEndpointBuilder,
                httpClient: httpClient,
                cacheStore: nil
            ),
            httpClient: httpClient,
            endpointBuilder: TCGDexEndpointBuilder(),
            cacheStore: nil,
            logger: nil
        )
    }

    // MARK: - Tests

    // A set present only in TCGDex (no Malie match) gets provider="tcgdex" and no malieCode.
    func test_build_tcgdexOnlySet_hasCorrectProvider() async throws {
        let builder = makeBuilder(
            malieIndexJSON: #"{}"#,
            seriesListJSON: #"[{"id":"swsh","name":"Sword & Shield"}]"#,
            seriesDetailByID: ["swsh": """
            {"id":"swsh","name":"Sword & Shield","sets":[
                {"id":"swsh1","name":"Sword & Shield","logo":"https://assets.tcgdex.net/en/swsh/swsh1/logo",
                 "symbol":"https://assets.tcgdex.net/univ/swsh/swsh1/symbol",
                 "cardCount":{"total":216,"official":202},"releaseDate":"2020-02-07"}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "swsh" }?.sets.first)
        XCTAssertEqual(set.provider, "tcgdex")
        XCTAssertNil(set.malieCode)
        XCTAssertEqual(set.tcgDexCode, "swsh1")
    }

    // A set whose TCGDex ID normalizes to a Malie code ("sv10" → "sv10") picks up Malie data.
    func test_build_malieMatchedSet_hasNoProviderAndCorrectLogoSymbol() async throws {
        let malieJSON = #"{"en-US":[{"path":"v1/sv10.en-US.json","name":"Destined Rivals","num":236,"hash":"abc","abbr":"DRI"}]}"#
        let builder = makeBuilder(
            malieIndexJSON: malieJSON,
            seriesListJSON: #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            seriesDetailByID: ["sv": """
            {"id":"sv","name":"Scarlet & Violet","sets":[
                {"id":"sv10","name":"Destined Rivals",
                 "logo":"https://assets.tcgdex.net/en/sv/sv10/logo",
                 "symbol":"https://assets.tcgdex.net/univ/sv/sv10/symbol",
                 "cardCount":{"total":250,"official":236},"releaseDate":"2025-05-30"}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "sv" }?.sets.first { $0.abbr == "DRI" })
        XCTAssertNil(set.provider)
        XCTAssertEqual(set.malieCode, "sv10")
        XCTAssertEqual(set.tcgDexCode, "sv10")
        XCTAssertEqual(set.symbol, "https://assets.tcgdex.net/univ/sv/sv10/symbol.png")
        XCTAssertEqual(set.languages["en-US"]?.logoURL, "https://assets.tcgdex.net/en/sv/sv10/logo.png")
        XCTAssertNotNil(set.languages["en-US"]?.maliePath)
    }

    // "sv01" normalizes to "sv1": match Malie code "sv1" from path "v1/sv1.en-US.json".
    func test_build_tcgDexLeadingZeroID_normalizesToMalieCode() async throws {
        let malieJSON = #"{"en-US":[{"path":"v1/sv1.en-US.json","name":"Scarlet & Violet","num":198,"hash":"abc","abbr":"SVI"}]}"#
        let builder = makeBuilder(
            malieIndexJSON: malieJSON,
            seriesListJSON: #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            seriesDetailByID: ["sv": """
            {"id":"sv","name":"Scarlet & Violet","sets":[
                {"id":"sv01","name":"Scarlet & Violet",
                 "cardCount":{"total":258,"official":198},"releaseDate":"2023-03-31"}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "sv" }?.sets.first { $0.abbr == "SVI" })
        XCTAssertNil(set.provider)
        XCTAssertEqual(set.malieCode, "sv1")
        XCTAssertEqual(set.tcgDexCode, "sv01")
    }

    // "sv03.5" normalizes to "sv3-5": match Malie code "sv3-5" from path.
    func test_build_tcgDexHalfSetID_normalizesToMalieCode() async throws {
        let malieJSON = #"{"en-US":[{"path":"v1/sv3-5.en-US.json","name":"151","num":165,"hash":"abc","abbr":"MEW"}]}"#
        let builder = makeBuilder(
            malieIndexJSON: malieJSON,
            seriesListJSON: #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            seriesDetailByID: ["sv": """
            {"id":"sv","name":"Scarlet & Violet","sets":[
                {"id":"sv03.5","name":"151",
                 "cardCount":{"total":207,"official":165},"releaseDate":"2023-09-22"}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "sv" }?.sets.first { $0.abbr == "MEW" })
        XCTAssertNil(set.provider)
        XCTAssertEqual(set.malieCode, "sv3-5")
        XCTAssertEqual(set.tcgDexCode, "sv03.5")
    }

    // SV series sets (Malie-matched) get full master set variants.
    func test_build_svSet_hasMasterVariants() async throws {
        let malieJSON = #"{"en-US":[{"path":"v1/sv1.en-US.json","name":"Scarlet & Violet","num":198,"hash":"abc","abbr":"SVI"}]}"#
        let builder = makeBuilder(
            malieIndexJSON: malieJSON,
            seriesListJSON: #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            seriesDetailByID: ["sv": """
            {"id":"sv","name":"Scarlet & Violet","sets":[
                {"id":"sv01","name":"Scarlet & Violet",
                 "cardCount":{"total":258,"official":198},"releaseDate":"2023-03-31"}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "sv" }?.sets.first)
        XCTAssertEqual(Set(set.masterSetVariants), Set(["reverseHolo", "pokeBallHolo", "masterBallHolo"]))
    }

    // SM series sets get only reverseHolo.
    func test_build_smSet_hasOnlyReverseHolo() async throws {
        let builder = makeBuilder(
            malieIndexJSON: #"{}"#,
            seriesListJSON: #"[{"id":"sm","name":"Sun & Moon"}]"#,
            seriesDetailByID: ["sm": """
            {"id":"sm","name":"Sun & Moon","sets":[
                {"id":"sm1","name":"Sun & Moon",
                 "cardCount":{"total":163,"official":149},"releaseDate":"2017-02-03"}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "sm" }?.sets.first)
        XCTAssertEqual(set.masterSetVariants, ["reverseHolo"])
    }

    // TCGDex-only sets get language entries for all 6 supported languages.
    func test_build_tcgdexOnlySet_hasAllSupportedLanguages() async throws {
        let builder = makeBuilder(
            malieIndexJSON: #"{}"#,
            seriesListJSON: #"[{"id":"swsh","name":"Sword & Shield"}]"#,
            seriesDetailByID: ["swsh": """
            {"id":"swsh","name":"Sword & Shield","sets":[
                {"id":"swsh1","name":"Sword & Shield",
                 "cardCount":{"total":216},"releaseDate":"2020-02-07"}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "swsh" }?.sets.first)
        for lang in ["en-US", "it-IT", "de-DE", "fr-FR", "es-ES", "pt-BR"] {
            XCTAssertNotNil(set.languages[lang], "Missing language entry for \(lang)")
        }
    }

    // Sets within a series are ordered newest-first using the global /v2/en/sets position map.
    func test_build_withinSeriesOrderNewestFirst() async throws {
        // Global sets list: sv01(pos=0), sv02(pos=1), sv03(pos=2) — sv03 is newest.
        let setsListJSON = #"[{"id":"sv01"},{"id":"sv02"},{"id":"sv03"}]"#
        let builder = makeBuilder(
            malieIndexJSON: #"{}"#,
            seriesListJSON: #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            seriesDetailByID: ["sv": """
            {"id":"sv","name":"Scarlet & Violet","sets":[
                {"id":"sv03","name":"Obsidian Flames","cardCount":{"total":197}},
                {"id":"sv01","name":"Scarlet & Violet","cardCount":{"total":258}},
                {"id":"sv02","name":"Paldea Evolved","cardCount":{"total":193}}
            ]}
            """],
            setsListJSON: setsListJSON
        )

        let catalog = try await builder.build()

        let sets = try XCTUnwrap(catalog.series.first { $0.id == "sv" }?.sets)
        XCTAssertEqual(sets.count, 3)
        XCTAssertEqual(sets[0].tcgDexCode, "sv03", "sv03 (newest, pos=2) must be first")
        XCTAssertEqual(sets[1].tcgDexCode, "sv02", "sv02 (pos=1) must be second")
        XCTAssertEqual(sets[2].tcgDexCode, "sv01", "sv01 (oldest, pos=0) must be last")
    }

    // mainSetCount comes from /v2/en/sets (authoritative), not from series-detail stubs.
    // Series stubs may omit cardCount entirely; the sets list always includes it.
    func test_build_mainSetCountFromSetsListNotSeriesStub() async throws {
        // Series stub has total=100; global sets list has official=236.
        let setsListJSON = #"[{"id":"sv10","cardCount":{"official":236,"total":250}}]"#
        let builder = makeBuilder(
            malieIndexJSON: #"{}"#,
            seriesListJSON: #"[{"id":"sv","name":"Scarlet & Violet"}]"#,
            seriesDetailByID: ["sv": """
            {"id":"sv","name":"Scarlet & Violet","sets":[
                {"id":"sv10","name":"Destined Rivals","cardCount":{"total":100}}
            ]}
            """],
            setsListJSON: setsListJSON
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "sv" }?.sets.first)
        XCTAssertEqual(set.mainSetCount, 236, "official count from /v2/en/sets must take priority")
    }

    // HTML tags and entities in Malie names are stripped/decoded.
    func test_build_malieNameWithHTMLTagsIsStripped() async throws {
        let malieJSON = #"{"en-US":[{"path":"v1/me01.en-US.json","name":"<i>Mega Evolution</i>","num":132,"hash":"abc","abbr":"MEG"}]}"#
        let builder = makeBuilder(
            malieIndexJSON: malieJSON,
            seriesListJSON: #"[{"id":"me","name":"Mega Evolution"}]"#,
            seriesDetailByID: ["me": """
            {"id":"me","name":"Mega Evolution","sets":[
                {"id":"me01","name":"Mega Evolution","cardCount":{"total":132}}
            ]}
            """]
        )

        let catalog = try await builder.build()

        let set = try XCTUnwrap(catalog.series.first { $0.id == "me" }?.sets.first)
        XCTAssertEqual(set.languages["en-US"]?.name, "Mega Evolution")
    }

    // SV is newer than SM and must appear first in the series list.
    func test_build_seriesOrderNewestFirst() async throws {
        let builder = makeBuilder(
            malieIndexJSON: #"{}"#,
            seriesListJSON: #"[{"id":"sv","name":"Scarlet & Violet"},{"id":"sm","name":"Sun & Moon"}]"#,
            seriesDetailByID: [
                "sv": """
                {"id":"sv","name":"Scarlet & Violet","sets":[
                    {"id":"sv01","name":"Scarlet & Violet",
                     "cardCount":{"total":258},"releaseDate":"2023-03-31"}
                ]}
                """,
                "sm": """
                {"id":"sm","name":"Sun & Moon","sets":[
                    {"id":"sm1","name":"Sun & Moon",
                     "cardCount":{"total":149},"releaseDate":"2017-02-03"}
                ]}
                """
            ]
        )

        let catalog = try await builder.build()

        let seriesIDs = catalog.series.map(\.id)
        let svIndex = try XCTUnwrap(seriesIDs.firstIndex(of: "sv"))
        let smIndex = try XCTUnwrap(seriesIDs.firstIndex(of: "sm"))
        XCTAssertLessThan(svIndex, smIndex, "sv (newer) should appear before sm (older)")
    }
}
