import XCTest
@testable import PokeTrainerLab

final class MalieSetIndexDTOTests: XCTestCase {
    func test_decode_supportsLanguageArrayShape() throws {
        let json = """
        {
          "it-IT": [
            {
              "path": "v0.1.9.12/sv8-5.it-IT.json",
              "name": "Evoluzioni Prismatiche",
              "num": 447,
              "hash": "hash-it",
              "abbr": "PRE"
            }
          ]
        }
        """

        let dto = try JSONDecoder().decode(
            MalieSetIndexDTO.self,
            from: Data(json.utf8)
        )

        XCTAssertEqual(dto.setsByLanguage["it-IT"]?.count, 1)
        XCTAssertEqual(dto.setsByLanguage["it-IT"]?.first?.abbr, "PRE")
    }

    func test_decode_supportsLanguageDictionaryShape() throws {
        let json = """
        {
          "en-US": {
            "sv8-5": {
              "path": "v0.1.9.12/sv8-5.en-US.json",
              "name": "Scarlet & Violet—Prismatic Evolutions",
              "num": 447,
              "hash": "hash-en",
              "abbr": "PRE"
            }
          }
        }
        """

        let dto = try JSONDecoder().decode(
            MalieSetIndexDTO.self,
            from: Data(json.utf8)
        )

        XCTAssertEqual(dto.setsByLanguage["en-US"]?.count, 1)
        XCTAssertEqual(dto.setsByLanguage["en-US"]?.first?.name, "Scarlet & Violet—Prismatic Evolutions")
    }
}
