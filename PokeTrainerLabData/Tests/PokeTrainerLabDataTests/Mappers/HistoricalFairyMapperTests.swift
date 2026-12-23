import Foundation
import Testing
import PokeTrainerLabDomain
@testable import PokeTrainerLabData

@Suite(.serialized)
final class HistoricalFairyMapperTests {
    @Test
    func testTCGDexHistoricalFairyTypeWeaknessAndCost() throws {
        let source = """
        {"id":"SM8b-001","localId":"001","name":"Fixture","category":"Pokemon","hp":100,
         "types":["Fairy"],"weaknesses":[{"type":"Fairy","value":"×2"}],
         "attacks":[{"name":"Fixture Attack","cost":["Fairy","Colorless"],"damage":20}]}
        """
        let dto = try JSONDecoder().decode(TCGDexCardDetailDTO.self, from: Data(source.utf8))
        let card = try #require(TCGDexMapper.mapCard(englishDetail: dto, localizedDetail: dto,
                                                     language: CardLanguage(identifier: "ja-JP"), fallbackSetCode: "SM8b", fallbackSetAbbreviation: "SM8b"))
        #expect((card.pokemonDetails?.types) == [.fairy])
        #expect((card.pokemonDetails?.weakness?.types) == [.fairy])
        let attack = try #require(card.rules.compactMap { rule -> CardAttack? in
            guard case let .attack(attack) = rule else { return nil }
            return attack
        }.first)
        #expect((attack.cost) == [.fairy, .colorless])
    }
}
