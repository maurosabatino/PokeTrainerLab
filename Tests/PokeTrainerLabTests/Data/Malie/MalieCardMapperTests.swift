import XCTest
@testable import PokeTrainerLab

final class MalieCardMapperTests: XCTestCase {
    func test_map_buildsIdentityFromTCGLExtension() throws {
        let json = """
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
        """
        let dto = try JSONDecoder().decode(MalieCardDTO.self, from: Data(json.utf8))

        let card = MalieCardMapper.map(dto)

        XCTAssertEqual(card.id, "por_62")
        XCTAssertEqual(card.identity.variantID, "por_62")
        XCTAssertEqual(card.identity.functionalCardID, "tcgl_archetype_0xmeowth")
        XCTAssertEqual(card.identity.deckLimitID, "decklimit_pokemon_meowth-ex_en-US")
        XCTAssertEqual(card.identity.localizedNameKey, "localized_pokemon_meowth-ex_en-US")
        XCTAssertEqual(card.identity.archetypeID, "0xmeowth")
        XCTAssertTrue(card.ruleIdentity.contains(.pokemonEx))
    }

    func test_map_marksAceSpecFromTags() throws {
        let json = """
        {
          "name": "Neo Upper Energy",
          "card_type": "ENERGY",
          "lang": "en-US",
          "collector_number": {
            "full": "162/162",
            "numerator": "162",
            "denominator": "162",
            "numeric": 162
          },
          "tags": ["ACE_SPEC"],
          "ext": {
            "tcgl": {
              "cardID": "tef_162",
              "archetypeID": "0xneo",
              "key": "tef"
            }
          }
        }
        """
        let dto = try JSONDecoder().decode(MalieCardDTO.self, from: Data(json.utf8))

        let card = MalieCardMapper.map(dto)

        XCTAssertTrue(card.ruleIdentity.contains(.aceSpec))
        XCTAssertEqual(card.energyDetails?.kind, .special)
    }

    func test_map_mapsTrainerSubtype() throws {
        let json = """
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
        """
        let dto = try JSONDecoder().decode(MalieCardDTO.self, from: Data(json.utf8))

        let card = MalieCardMapper.map(dto)

        XCTAssertEqual(card.cardType, .trainer)
        XCTAssertEqual(card.trainerDetails?.subtype, .item)
        XCTAssertEqual(card.trainerDetails?.rawSubtype, "ITEM")
    }

    func test_map_allowsMissingCollectorNumberDenominator() throws {
        let json = """
        {
          "name": "Example Card",
          "card_type": "POKEMON",
          "lang": "en-US",
          "collector_number": {
            "full": "005",
            "numerator": "005",
            "numeric": 5
          },
          "ext": {
            "tcgl": {
              "cardID": "example_5",
              "archetypeID": "0xexample",
              "key": "example"
            }
          }
        }
        """

        let dto = try JSONDecoder().decode(
            MalieCardDTO.self,
            from: Data(json.utf8)
        )

        let card = MalieCardMapper.map(dto)

        XCTAssertEqual(card.collectorNumber.full, "005")
        XCTAssertEqual(card.collectorNumber.numerator, "005")
        XCTAssertEqual(card.collectorNumber.denominator, "")
        XCTAssertEqual(card.collectorNumber.numeric, 5)
    }
}
