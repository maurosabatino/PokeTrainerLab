import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class FilterCardsUseCaseTests {
    private let filterUseCase = FilterCardsUseCase()
    private let indexUseCase = BuildCardSearchIndexUseCase()

    private func ids(_ cards: [PokemonCard]) -> [String] { cards.map(\.id) }

    @Test
    func test_queryMatchesAcrossNameAndText() {
        let pikachu = TestCardFactory.make(.init(id: "p1", name: "Pikachu"))
        let charizard = TestCardFactory.make(.init(
            id: "c1", name: "Charizard",
            attacks: [CardAttack(name: "Fire Spin", text: "Discard 2 Fire", cost: [.fire, .fire], damage: nil)]
        ))
        let cards = [pikachu, charizard]
        let index = indexUseCase.execute(cards: cards)
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(query: "Pikachu"))) == ["p1"])
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(query: "Fire Spin"))) == ["c1"])
    }

    @Test
    func test_cardTypeFilter() {
        let pokemon = TestCardFactory.make(.init(id: "p1", name: "P"))
        let trainer = TestCardFactory.make(.init(id: "t1", name: "T", cardType: .trainer, trainerSubtype: .supporter))
        let cards = [pokemon, trainer]
        let index = indexUseCase.execute(cards: cards)
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(cardTypes: [.trainer]))) == ["t1"])
    }

    @Test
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
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(tags: [.aceSpec]))) == ["a1"])
    }

    @Test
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
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(minimumDamage: 100))) == ["s1"])
    }

    @Test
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
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(onlyCardsWithAttacks: true))) == ["a"])
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(onlyCardsWithAbilities: true))) == ["b"])
    }

    @Test
    func test_cardWithoutIndex_isFilteredOut() {
        let card = TestCardFactory.make(.init(id: "x", name: "X"))
        // empty index map → no card resolves → empty result
        #expect((filterUseCase.execute(cards: [card], index: [:], filter: CardFilter()).count) == 0)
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

    @Test
    func test_formatFilter_defaultAll_keepsEveryCard() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        #expect((CardFilter().formatFilter) == .all)
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter())) == ["std", "rot", "old", "energy"])
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(formatFilter: .all))) == ["std", "rot", "old", "energy"])
    }

    @Test
    func test_formatFilter_standardOnly_keepsStandardLegalAndBasicEnergy() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(formatFilter: .standard))) == ["std", "energy"])
    }

    @Test
    func test_formatFilter_expanded_keepsRotatedButNotMarklessCards() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: CardFilter(formatFilter: .expanded))) == ["std", "rot", "energy"])
    }

    @Test
    func test_formatFilter_composesWithQueryAndCardType() {
        let cards = formatFixture()
        let index = indexUseCase.execute(cards: cards)
        let filter = CardFilter(query: "Card", cardTypes: [.pokemon], formatFilter: .standard)
        #expect(ids(filterUseCase.execute(cards: cards, index: index, filter: filter)) == ["std"])
    }

    @Test
    func test_groupedSearchCapsPrintingsNotVariantsAndSeparatesLanguages() throws {
        let regular = TestCardFactory.make(.init(id: "base", name: "Pineco", language: .italian))
        let reverse = TestCardFactory.make(.init(id: "reverse", name: "Pineco", foil: .init(type: "reverse"), language: .italian))
        let english = TestCardFactory.make(.init(id: "english", name: "Pineco", language: .english))
        let different = TestCardFactory.make(.init(id: "different", name: "Pineco", functionalCardID: "different", language: .italian))
        let cards = [reverse, english, regular, different]
        let index = indexUseCase.execute(cards: cards)
        let first = try #require(filterUseCase.executeGrouped(
            cards: cards, index: index, filter: .init(query: "pineco"), limit: 1
        ))
        #expect(first.totalCount == 3)
        #expect(first.slots.count == 1)
        #expect(first.slots.first?.representative.id == regular.id)
        #expect(first.slots.first?.variants.map(\.id) == [regular.id, reverse.id])
        let complete = try #require(filterUseCase.executeGrouped(
            cards: cards, index: index, filter: .init(query: "pineco"), limit: 3
        ))
        #expect(complete.slots.count == 3)
        #expect(Set(complete.slots.map(\.id)).count == 3)
        #expect(complete.slots.map(\.representative.id) == ["base", "english", "different"])
    }

    @Test
    func test_cappedExecute_materializesLimitButCountsEveryMatch() {
        let cards = (0..<5).map { TestCardFactory.make(.init(id: "p\($0)", name: "Pineco \($0)")) }
        let index = indexUseCase.execute(cards: cards)
        let capped = filterUseCase.execute(
            cards: cards, index: index, filter: CardFilter(query: "pineco"), limit: 2
        )
        #expect((capped.map { ids($0.cards) }) == ["p0", "p1"])
        #expect((capped?.totalCount) == 5)
        #expect((capped?.isTruncated) == true)

        let zero = filterUseCase.execute(
            cards: cards, index: index, filter: CardFilter(query: "pineco"), limit: 0
        )
        #expect((zero?.cards.count) == 0)
        #expect((zero?.totalCount) == 5)

        let uncapped = filterUseCase.execute(
            cards: cards, index: index, filter: CardFilter(query: "pineco"), limit: 50
        )
        #expect((uncapped?.cards.count) == 5)
        #expect((uncapped?.isTruncated) == false)
    }
}
