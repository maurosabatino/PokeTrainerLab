import XCTest
@testable import PokeTrainerLabDomain

final class FilterCardsUseCaseTests: XCTestCase {

    private let filterUseCase = FilterCardsUseCase()
    private let indexUseCase = BuildCardSearchIndexUseCase()

    private func ids(_ cards: [PokemonCard]) -> [String] { cards.map(\.id) }

    func test_queryMatchesAcrossNameAndText() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let charizard = TestCardFactory.make(.init(
            id: "c1", name: "Charizard",
            attacks: [CardAttack(name: "Fire Spin", text: "Discard 2 Fire", cost: [.fire, .fire], damage: nil)]
        ))
        let cards = [pikachu, charizard]
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(query: "Pikachu"))),
            ["p1"]
        )
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(query: "Fire Spin"))),
            ["c1"]
        )
    }

    func test_cardTypeFilter() {
        let pokemon = TestCardFactory.make(.init(id: "p1", name: "P"))
        let trainer = TestCardFactory.make(.init(id: "t1", name: "T", cardType: .trainer, trainerSubtype: .supporter))
        let cards = [pokemon, trainer]
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(cardTypes: [.trainer]))),
            ["t1"]
        )
    }

    func test_tagFilter_requiresAllSelectedTags() {
        let ace = TestCardFactory.make(.init(
            id: "a1", name: "Ace", cardType: .trainer,
            ruleMarks: [.aceSpec], trainerSubtype: .item
        ))
        let nonAce = TestCardFactory.make(.init(
            id: "n1", name: "Plain", cardType: .trainer, trainerSubtype: .item
        ))
        let cards = [ace, nonAce]
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(tags: [.aceSpec]))),
            ["a1"]
        )
    }

    func test_minimumDamage_excludesLowDamageCards() {
        let weak = TestCardFactory.make(.init(
            id: "w1", name: "Weak",
            attacks: [CardAttack(name: "Tackle", text: nil, cost: [], damage: CardDamage(amount: 20, rawValue: "20"))]
        ))
        let strong = TestCardFactory.make(.init(
            id: "s1", name: "Strong",
            attacks: [CardAttack(name: "Blast", text: nil, cost: [], damage: CardDamage(amount: 200, rawValue: "200"))]
        ))
        let cards = [weak, strong]
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(minimumDamage: 100))),
            ["s1"]
        )
    }

    func test_onlyCardsWithAttacks_andAbilities() {
        let attackOnly = TestCardFactory.make(.init(
            id: "a", name: "AttackOnly",
            attacks: [CardAttack(name: "X", text: nil, cost: [], damage: nil)]
        ))
        let abilityOnly = TestCardFactory.make(.init(
            id: "b", name: "AbilityOnly",
            abilities: [CardAbility(name: "Stay Cool", text: nil)]
        ))
        let cards = [attackOnly, abilityOnly]
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(onlyCardsWithAttacks: true))),
            ["a"]
        )
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(onlyCardsWithAbilities: true))),
            ["b"]
        )
    }

    func test_cardWithoutIndex_isFilteredOut() {
        let card = TestCardFactory.make(.init(id: "x", name: "X"))
        // empty index map → no card resolves → empty result
        XCTAssertEqual(
            filterUseCase.execute(cards: [card], index: [:], filter: CardFilter()).count,
            0
        )
    }
}
