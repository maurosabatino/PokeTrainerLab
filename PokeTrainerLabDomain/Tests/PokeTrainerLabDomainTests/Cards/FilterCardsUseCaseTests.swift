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

    // MARK: - Format (regulation mark) filter

    private func formatFixture() -> [PokemonCard] {
        [
            TestCardFactory.make(.init(id: "std", name: "StandardCard", regulationMark: "H")),
            TestCardFactory.make(.init(id: "rot", name: "RotatedCard", regulationMark: "E")),
            TestCardFactory.make(.init(id: "old", name: "NoMarkCard", regulationMark: nil)),
            TestCardFactory.make(.init(
                id: "energy", name: "BasicEnergy", cardType: .energy,
                regulationMark: nil, energyKind: .basic
            ))
        ]
    }

    func test_formatFilter_defaultAll_keepsEveryCard() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(CardFilter().formatFilter, .all)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter())),
            ["std", "rot", "old", "energy"]
        )
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(formatFilter: .all))),
            ["std", "rot", "old", "energy"]
        )
    }

    func test_formatFilter_standardOnly_keepsStandardLegalAndBasicEnergy() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(formatFilter: .standard))),
            ["std", "energy"]
        )
    }

    func test_formatFilter_expanded_keepsRotatedButNotMarklessCards() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        XCTAssertEqual(
            ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(formatFilter: .expanded))),
            ["std", "rot", "energy"]
        )
    }

    func test_formatFilter_composesWithQueryAndCardType() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        let filter = CardFilter(query: "Card", cardTypes: [.pokemon], formatFilter: .standard)
        XCTAssertEqual(ids(filterUseCase.execute(cards: cards, index: index, filter: filter)), ["std"])
    }

    func test_cappedExecute_materializesLimitButCountsEveryMatch() {
        let cards = (0..<5).map { TestCardFactory.make(.init(id: "p\($0)", name: "Pineco \($0)")) }
        let index = indexUseCase.execute(cards: cards)
        let capped = filterUseCase.execute(
            cards: cards, index: index, filter: CardFilter(query: "pineco"), limit: 2
        )
        XCTAssertEqual(capped.map { ids($0.cards) }, ["p0", "p1"])
        XCTAssertEqual(capped?.totalCount, 5)
        XCTAssertEqual(capped?.isTruncated, true)

        let zero = filterUseCase.execute(
            cards: cards, index: index, filter: CardFilter(query: "pineco"), limit: 0
        )
        XCTAssertEqual(zero?.cards.count, 0)
        XCTAssertEqual(zero?.totalCount, 5)

        let uncapped = filterUseCase.execute(
            cards: cards, index: index, filter: CardFilter(query: "pineco"), limit: 50
        )
        XCTAssertEqual(uncapped?.cards.count, 5)
        XCTAssertEqual(uncapped?.isTruncated, false)
    }
}
