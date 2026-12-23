import Foundation
import XCTest
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

final class HistoricalFairyMapperTests: XCTestCase {
    func testTCGDexHistoricalFairyTypeWeaknessAndCost() throws {
        let source = """
        {"id":"SM8b-001","localId":"001","name":"Fixture","category":"Pokemon","hp":100,
         "types":["Fairy"],"weaknesses":[{"type":"Fairy","value":"×2"}],
         "attacks":[{"name":"Fixture Attack","cost":["Fairy","Colorless"],"damage":20}]}
        """
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(source.utf8))
        let card = try XCTUnwrap(TCGDexMapper.mapCard(englishDetail: dto, localizedDetail: dto,
            language: CardLanguage(identifier: "ja-JP"), fallbackSetCode: "SM8b", fallbackSetAbbreviation: "SM8b"))
        XCTAssertEqual(card.pokemonDetails?.types, [.fairy])
        XCTAssertEqual(card.pokemonDetails?.weakness?.types, [.fairy])
        let attack = try XCTUnwrap(card.rules.compactMap { rule -> CardAttack? in
            guard case let .attack(attack) = rule else { return nil }
            return attack
        }.first)
        XCTAssertEqual(attack.cost, [.fairy, .colorless])
    }
}
