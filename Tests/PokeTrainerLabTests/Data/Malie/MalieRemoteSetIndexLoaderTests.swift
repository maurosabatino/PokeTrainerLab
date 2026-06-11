import XCTest
@testable import PokeTrainerLab

final class MalieRemoteSetIndexLoaderTests: XCTestCase {
    func test_loadSets_returnsRemoteSetsAndCachesIndex() async throws {
        let json = """
        {
          "it-IT": [
            {
              "path": "v0.1.9.12/me3.it-IT.json",
              "name": "Megaevoluzione",
              "num": 203,
              "hash": "hash-me3",
              "abbr": "MEG"
            }
          ]
        }
        """

        let cache = InMemoryMalieCacheStore()
        let client = MockMalieHTTPClient(
            result: .success(Data(json.utf8))
        )

        let sut = MalieRemoteSetIndexLoader(
            httpClient: client,
            cacheStore: cache
        )

        let sets = try await sut.loadSets(
            language: CardLanguage(identifier: "it-IT")
        )

        XCTAssertEqual(sets.count, 1)
        XCTAssertEqual(sets.first?.code, "me3")
        XCTAssertNotNil(try cache.data(for: .index))
    }

    func test_loadSets_usesCacheWhenRemoteFails() async throws {
        let json = """
        {
          "it-IT": [
            {
              "path": "v0.1.9.12/sv8.it-IT.json",
              "name": "Scintille Folgoranti",
              "num": 417,
              "hash": "hash-sv8",
              "abbr": "SSP"
            }
          ]
        }
        """

        let cache = InMemoryMalieCacheStore()
        try cache.save(
            Data(json.utf8),
            for: .index
        )

        let client = MockMalieHTTPClient(
            result: .failure(MalieRemoteError.invalidStatusCode(500))
        )

        let sut = MalieRemoteSetIndexLoader(
            httpClient: client,
            cacheStore: cache
        )

        let sets = try await sut.loadSets(
            language: CardLanguage(identifier: "it-IT")
        )

        XCTAssertEqual(sets.count, 1)
        XCTAssertEqual(sets.first?.code, "sv8")
    }
}
