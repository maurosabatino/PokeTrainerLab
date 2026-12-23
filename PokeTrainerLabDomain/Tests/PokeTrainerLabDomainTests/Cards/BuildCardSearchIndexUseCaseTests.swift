import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class BuildCardSearchIndexUseCaseTests {
    private let useCase = BuildCardSearchIndexUseCase()

    @Test
    func test_indexExposesIdentityFieldsAndTags() {
        let card = TestCardFactory.make(.init(
            id: "p1", name: "Pikachu",
            attacks: [CardAttack(name: "Thunder", text: "Big zap",
                                 cost: [.lightning], damage: CardDamage(amount: 130, rawValue: "130"))],
            abilities: [CardAbility(name: "Static", text: nil)]
        ))
        let index = useCase.execute(card: card)
        #expect((index.cardID) == "p1")
        #expect((index.attackNames) == ["Thunder"])
        #expect((index.abilityNames) == ["Static"])
        #expect((index.maxAttackDamage) == 130)
        #expect(index.tags.contains(.hasAttack))
        #expect(index.tags.contains(.hasAbility))
        #expect(index.tags.contains(.highDamage))
    }

    @Test
    func test_buildBatch_returnsDictionaryKeyedByCardID() {
        let cards = (0 ..< 3).map { index in
            TestCardFactory.make(.init(id: "card-\(index)", name: "N\(index)"))
        }
        let map = useCase.execute(cards: cards)
        #expect((map.count) == 3)
        #expect(map["card-0"] != nil)
        #expect(map["card-2"] != nil)
    }

    @Test
    func test_queryMatching_caseAndDiacriticInsensitive() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Pokémon"))
        let index = useCase.execute(card: card)
        #expect(index.matches("POKEMON"))
        #expect(index.matches("pokemon"))
    }

    @Test
    func test_emptyQuery_matchesAnything() {
        let card = TestCardFactory.make(.init(id: "p1", name: "X"))
        #expect(useCase.execute(card: card).matches(""))
    }
}
