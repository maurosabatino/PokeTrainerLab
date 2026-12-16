import XCTest
@testable import PokeTrainerLabDomain

final class BuildCardSearchIndexUseCaseTests: XCTestCase {
    private let useCase = BuildCardSearchIndexUseCase()

    func test_indexExposesIdentityFieldsAndTags() {
        let card = TestCardFactory.make(.init(
            id: "p1", name: "Pikachu",
            attacks: [CardAttack(name: "Thunder", text: "Big zap",
                                 cost: [.lightning], damage: CardDamage(amount: 130, rawValue: "130"))],
            abilities: [CardAbility(name: "Static", text: nil)]
        ))
        let index = useCase.execute(card: card)
        XCTAssertEqual(index.cardID, "p1")
        XCTAssertEqual(index.attackNames, ["Thunder"])
        XCTAssertEqual(index.abilityNames, ["Static"])
        XCTAssertEqual(index.maxAttackDamage, 130)
        XCTAssertTrue(index.tags.contains(.hasAttack))
        XCTAssertTrue(index.tags.contains(.hasAbility))
        XCTAssertTrue(index.tags.contains(.highDamage))
    }

    func test_buildBatch_returnsDictionaryKeyedByCardID() {
        let cards = (0 ..< 3).map { index in
            TestCardFactory.make(.init(id: "card-\(index)", name: "N\(index)"))
        }
        let map = useCase.execute(cards: cards)
        XCTAssertEqual(map.count, 3)
        XCTAssertNotNil(map["card-0"])
        XCTAssertNotNil(map["card-2"])
    }

    func test_queryMatching_caseAndDiacriticInsensitive() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Pokémon"))
        let index = useCase.execute(card: card)
        XCTAssertTrue(index.matches("POKEMON"))
        XCTAssertTrue(index.matches("pokemon"))
    }

    func test_emptyQuery_matchesAnything() {
        let card = TestCardFactory.make(.init(id: "p1", name: "X"))
        XCTAssertTrue(useCase.execute(card: card).matches(""))
    }
}
