import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class EnergyTypeTests {
    @Test
    func testHistoricalFairyProviderAndJSONRoundTrip() throws {
        #expect(EnergyType(rawValue: "FAIRY" as String?) == .fairy)
        #expect(EnergyType(rawValue: "Fairy" as String?) == .fairy)
        #expect(EnergyType(rawValue: "fairy" as String?) == .fairy)
        #expect(EnergyType(rawValue: "unsupported" as String?) == .unknown)
        let data = try JSONEncoder().encode(EnergyType.fairy)
        #expect(String(decoding: data, as: UTF8.self) == "\"fairy\"")
        #expect((try JSONDecoder().decode(EnergyType.self, from: data)) == .fairy)
        #expect((EnergyType.fairy) != .psychic)
    }

    @Test
    func testHistoricalWeaknessAndAttackCostRemainDistinct() throws {
        let weakness = CardWeakness(types: [.fairy], operatorSymbol: "×", amount: 2)
        let attack = CardAttack(name: "Test", cost: [.fairy, .colorless])
        let rules: [CardRuleBlock] = [.attack(attack)]
        #expect((try JSONDecoder().decode(CardWeakness.self, from: JSONEncoder().encode(weakness))) == weakness)
        #expect((try JSONDecoder().decode([CardRuleBlock].self, from: JSONEncoder().encode(rules))) == rules)
    }
}
