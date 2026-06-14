import XCTest
@testable import PokeTrainerLab

final class MalieRemoteExpansionLoaderTests: XCTestCase {
    func test_loadCards_downloadsAndCachesSetCards() async throws {
        let json = """
        [
          {
            "name": "Meowth ex",
            "card_type": "POKEMON",
            "lang": "en-US",
            "collector_number": {
              "full": "062/088",
              "numerator": "062",
              "denominator": "088",
              "numeric": 62
            },
            "tags": ["EX_LOWER"],
            "ext": {
              "tcgl": {
                "cardID": "por_62",
                "archetypeID": "0xmeowth",
                "key": "por"
              }
            }
          }
        ]
        """

        let cache = InMemoryMalieCacheStore()
        let client = MockMalieHTTPClient(
            result: .success(Data(json.utf8))
        )

        let sut = MalieRemoteExpansionLoader(
            httpClient: client,
            cacheStore: cache
        )

        let set = CardSet(
            id: "por_en-US",
            code: "por",
            name: "Phantasmal Flames",
            abbreviation: "POR",
            language: CardLanguage(identifier: "en-US"),
            recordsCount: 1,
            resourcePath: "v0.1.9.12/por.en-US.json",
            hash: "hash",
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )

        let cards = try await sut.loadCards(set: set)

        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.id, "por_62")
        XCTAssertNotNil(
            try cache.data(
                for: .set(
                    resourcePath: "v0.1.9.12/por.en-US.json",
                    hash: "hash"
                )
            )
        )
    }

    func test_loadCards_usesCacheWhenRemoteFails() async throws {
        let json = """
        [
          {
            "name": "Rare Candy",
            "card_type": "TRAINER",
            "subtype": "ITEM",
            "lang": "en-US",
            "collector_number": {
              "full": "256/198",
              "numerator": "256",
              "denominator": "198",
              "numeric": 256
            },
            "ext": {
              "tcgl": {
                "cardID": "svi_256",
                "archetypeID": "0xrare",
                "key": "svi"
              }
            }
          }
        ]
        """

        let resourcePath = "v0.1.9.12/svi.en-US.json"
        let cache = InMemoryMalieCacheStore()

        try cache.save(
            Data(json.utf8),
            for: .set(resourcePath: resourcePath)
        )

        let client = MockMalieHTTPClient(
            result: .failure(MalieRemoteError.invalidStatusCode(500))
        )

        let sut = MalieRemoteExpansionLoader(
            httpClient: client,
            cacheStore: cache
        )

        let set = CardSet(
            id: "svi_en-US",
            code: "svi",
            name: "Scarlet & Violet",
            abbreviation: "SVI",
            language: CardLanguage(identifier: "en-US"),
            recordsCount: 1,
            resourcePath: resourcePath,
            hash: "hash",
            logoURL: nil,
            symbolURL: nil,
            seriesID: "",
            sortOrder: 0
        )

        let cards = try await sut.loadCards(set: set)

        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.id, "svi_256")
    }
}
