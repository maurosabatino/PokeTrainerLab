import XCTest
@testable import PokeTrainerLab

// MARK: - URL-map mock

private final class URLMapMockHTTPDataClient: HTTPDataClient, @unchecked Sendable {
    var responses: [String: Result<Data, Error>] = [:]

    func data(from url: URL) async throws -> Data {
        guard let result = responses[url.absoluteString] else {
            throw HTTPDataClientError.invalidStatusCode(404)
        }
        return try result.get()
    }
}

// MARK: - Tests

final class TCGDexRemoteExpansionLoaderTests: XCTestCase {

    private let endpointBuilder = TCGDexEndpointBuilder()
    private let english = CardLanguage(identifier: "en-US")
    private let italian = CardLanguage(identifier: "it-IT")

    // A card with both normal and reverse variants expands into 2 TCGDexCardVariants.
    func test_load_expandsReverseHoloVariant() async throws {
        let setCode = "swsh1"
        let setListJSON = """
        {"cards":[{"id":"swsh1-1","localId":"1"}],"logo":null,"symbol":null}
        """
        let cardJSON = """
        {"id":"swsh1-1","localId":"1","name":"Grookey","category":"Pokemon",
         "variants":{"normal":true,"reverse":true,"holo":false}}
        """

        let client = URLMapMockHTTPDataClient()
        client.responses[endpointBuilder.setURL(setCode: setCode, language: english).absoluteString] =
            .success(Data(setListJSON.utf8))
        client.responses[endpointBuilder.cardURL(setCode: setCode, localId: "1", language: english).absoluteString] =
            .success(Data(cardJSON.utf8))

        let sut = TCGDexRemoteExpansionLoader(httpClient: client, cacheStore: nil)
        let result = try await sut.load(setCode: setCode, language: english)

        XCTAssertEqual(result.variants.count, 2)
        let variantIDs = result.variants.map(\.variantID)
        XCTAssertTrue(variantIDs.contains("swsh1_1"), "base variant must exist")
        XCTAssertTrue(variantIDs.contains("swsh1_1_rv"), "reverse holo variant must exist")
    }

    // A card with firstEdition=true expands to include a _1ed variant.
    func test_load_expandsFirstEditionVariant() async throws {
        let setCode = "base1"
        let setListJSON = """
        {"cards":[{"id":"base1-4","localId":"4"}],"logo":null,"symbol":null}
        """
        let cardJSON = """
        {"id":"base1-4","localId":"4","name":"Charizard","category":"Pokemon",
         "variants":{"normal":false,"holo":true,"firstEdition":true}}
        """

        let client = URLMapMockHTTPDataClient()
        client.responses[endpointBuilder.setURL(setCode: setCode, language: english).absoluteString] =
            .success(Data(setListJSON.utf8))
        client.responses[endpointBuilder.cardURL(setCode: setCode, localId: "4", language: english).absoluteString] =
            .success(Data(cardJSON.utf8))

        let sut = TCGDexRemoteExpansionLoader(httpClient: client, cacheStore: nil)
        let result = try await sut.load(setCode: setCode, language: english)

        XCTAssertEqual(result.variants.count, 2)
        let variantIDs = result.variants.map(\.variantID)
        XCTAssertTrue(variantIDs.contains("base1_4"), "base variant must exist")
        XCTAssertTrue(variantIDs.contains("base1_4_1ed"), "first edition variant must exist")
    }

    // A card present only in English (missing from the target language) falls back to English.
    func test_load_fallsBackToEnglishForMissingCard() async throws {
        let setCode = "swsh1"
        let itSetListJSON = """
        {"cards":[{"id":"swsh1-1","localId":"1"}],"logo":null,"symbol":null}
        """
        let enSetListJSON = """
        {"cards":[{"id":"swsh1-1","localId":"1"},{"id":"swsh1-2","localId":"2"}],"logo":null,"symbol":null}
        """
        let card1JSON = """
        {"id":"swsh1-1","localId":"1","name":"Grookey","category":"Pokemon",
         "variants":{"normal":true,"reverse":false}}
        """
        let card2JSON = """
        {"id":"swsh1-2","localId":"2","name":"Thwackey","category":"Pokemon",
         "variants":{"normal":true,"reverse":false}}
        """

        let client = URLMapMockHTTPDataClient()
        client.responses[endpointBuilder.setURL(setCode: setCode, language: italian).absoluteString] =
            .success(Data(itSetListJSON.utf8))
        client.responses[endpointBuilder.setURL(setCode: setCode, language: english).absoluteString] =
            .success(Data(enSetListJSON.utf8))
        client.responses[endpointBuilder.cardURL(setCode: setCode, localId: "1", language: italian).absoluteString] =
            .success(Data(card1JSON.utf8))
        client.responses[endpointBuilder.cardURL(setCode: setCode, localId: "2", language: english).absoluteString] =
            .success(Data(card2JSON.utf8))

        let sut = TCGDexRemoteExpansionLoader(httpClient: client, cacheStore: nil)
        let result = try await sut.load(setCode: setCode, language: italian)

        XCTAssertEqual(result.variants.count, 2, "one IT card + one EN fallback card = 2 variants")
        let variantIDs = result.variants.map(\.variantID)
        XCTAssertTrue(variantIDs.contains("swsh1_1"))
        XCTAssertTrue(variantIDs.contains("swsh1_2"))
    }

    // TCGDex sometimes sends damage as Int (120) instead of String ("120+").
    // The card must decode successfully in both cases.
    func test_load_decodesAttackWithIntegerDamage() async throws {
        let setCode = "A2b"
        let setListJSON = """
        {"cards":[{"id":"A2b-107","localId":"107"}],"logo":null,"symbol":null}
        """
        let cardJSON = """
        {"id":"A2b-107","localId":"107","name":"Pikachu","category":"Pokemon",
         "attacks":[{"name":"Thunder Shock","damage":30,"cost":["Lightning"]}],
         "variants":{"normal":true,"reverse":false}}
        """

        let client = URLMapMockHTTPDataClient()
        client.responses[endpointBuilder.setURL(setCode: setCode, language: english).absoluteString] =
            .success(Data(setListJSON.utf8))
        client.responses[endpointBuilder.cardURL(setCode: setCode, localId: "107", language: english).absoluteString] =
            .success(Data(cardJSON.utf8))

        let sut = TCGDexRemoteExpansionLoader(httpClient: client, cacheStore: nil)
        let result = try await sut.load(setCode: setCode, language: english)

        XCTAssertEqual(result.variants.count, 1, "card must not be dropped due to Int damage")
        XCTAssertEqual(result.variants.first?.dto.attacks?.first?.damage, "30")
    }

    // Logo/symbol URLs are returned in the result.
    func test_load_returnsLogoAndSymbolURL() async throws {
        let setCode = "swsh1"
        let setListJSON = """
        {"cards":[],"logo":"https://assets.tcgdex.net/en/swsh/swsh1/logo",
         "symbol":"https://assets.tcgdex.net/univ/swsh/swsh1/symbol"}
        """

        let client = URLMapMockHTTPDataClient()
        client.responses[endpointBuilder.setURL(setCode: setCode, language: english).absoluteString] =
            .success(Data(setListJSON.utf8))

        let sut = TCGDexRemoteExpansionLoader(httpClient: client, cacheStore: nil)
        let result = try await sut.load(setCode: setCode, language: english)

        XCTAssertEqual(result.logoURL, "https://assets.tcgdex.net/en/swsh/swsh1/logo")
        XCTAssertEqual(result.symbolURL, "https://assets.tcgdex.net/univ/swsh/swsh1/symbol")
    }
}
