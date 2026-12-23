import Foundation
import XCTest
@testable import PokeTrainerLabDomain

final class EnergyTypeTests: XCTestCase {
    func testHistoricalFairyProviderAndJSONRoundTrip() throws {
        XCTAssertEqual(EnergyType(rawValue: "FAIRY" as String?), .fairy)
        XCTAssertEqual(EnergyType(rawValue: "Fairy" as String?), .fairy)
        XCTAssertEqual(EnergyType(rawValue: "fairy" as String?), .fairy)
        XCTAssertEqual(EnergyType(rawValue: "unsupported" as String?), .unknown)
        let data = try JSONEncoder().encode(EnergyType.fairy)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"fairy\"")
        XCTAssertEqual(try JSONDecoder().decode(EnergyType.self, from: data), .fairy)
        XCTAssertNotEqual(EnergyType.fairy, .psychic)
    }

    func testHistoricalWeaknessAndAttackCostRemainDistinct() throws {
        let weakness = CardWeakness(types: [.fairy], operatorSymbol: "×", amount: 2)
        let attack = CardAttack(name: "Test", cost: [.fairy, .colorless])
        let rules: [CardRuleBlock] = [.attack(attack)]
        XCTAssertEqual(try JSONDecoder().decode(CardWeakness.self, from: JSONEncoder().encode(weakness)), weakness)
        XCTAssertEqual(try JSONDecoder().decode([CardRuleBlock].self, from: JSONEncoder().encode(rules)), rules)
    }
}
