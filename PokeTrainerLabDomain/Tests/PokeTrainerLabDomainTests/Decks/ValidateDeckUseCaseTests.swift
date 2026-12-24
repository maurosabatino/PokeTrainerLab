import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class ValidateDeckUseCaseTests {
    private let useCase = ValidateDeckUseCase()

    private func deckCard(_ card: PokemonCard, quantity: Int) -> DeckCard {
        DeckCard(
            variantID: card.id,
            functionalCardID: card.identity.functionalCardID,
            deckLimitID: card.identity.deckLimitID,
            section: section(for: card.cardType),
            quantity: quantity
        )
    }

    private func section(for type: CardType) -> DeckSection {
        switch type {
        case .pokemon: .pokemon
        case .trainer: .trainer
        case .energy: .energy
        case .unknown: .unknown
        }
    }

    private func legalSixtyCardDeck() -> (Deck, [PokemonCard]) {
        let pokemon = TestCardFactory.make(.init(id: "p1", name: "Pokemon1"))
        let trainer = TestCardFactory.make(.init(
            id: "t1", name: "Trainer1", cardType: .trainer, trainerSubtype: .item
        ))
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Energy1", cardType: .energy, energyKind: .basic
        ))
        let cards = [pokemon, trainer, energy]
        let deck = Deck(
            name: "Test",
            cards: [
                deckCard(pokemon, quantity: 4),
                deckCard(trainer, quantity: 4),
                deckCard(energy, quantity: 52)
            ]
        )
        return (deck, cards)
    }

    @Test
    func test_happyPath_returnsNoIssues() {
        let (deck, catalog) = legalSixtyCardDeck()
        #expect(useCase.execute(deck: deck, catalog: catalog).isEmpty)
    }

    @Test
    func test_invalidTotalCards_flagged() {
        let pokemon = TestCardFactory.make(.init(id: "p1", name: "X"))
        let deck = Deck(name: "Short", cards: [deckCard(pokemon, quantity: 1)])
        let issues = useCase.execute(deck: deck, catalog: [pokemon])
        #expect(issues.contains(DeckValidationIssue.invalidTotalCards(current: 1, expected: 60)))
    }

    @Test
    func test_tooManyCopies_flaggedForNonBasicEnergy() {
        let pokemon = TestCardFactory.make(.init(id: "p1", name: "X"))
        let trainer = TestCardFactory.make(.init(
            id: "t1", name: "Trainer", cardType: .trainer, trainerSubtype: .item
        ))
        // 5 copies of the trainer; max is 4.
        let deck = Deck(name: "TooMany", cards: [
            deckCard(pokemon, quantity: 0),
            deckCard(trainer, quantity: 5)
        ])
        let issues = useCase.execute(deck: deck, catalog: [pokemon, trainer])
        #expect(issues.contains(where: {
            if case let .tooManyCopies(_, quantity, maximum) = $0 {
                return quantity == 5 && maximum == 4
            }
            return false
        }))
    }

    @Test
    func test_unlimitedBasicEnergy_doesNotTriggerCopyLimit() {
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Energy1", cardType: .energy, energyKind: .basic
        ))
        let deck = Deck(name: "Energy", cards: [deckCard(energy, quantity: 20)])
        let issues = useCase.execute(deck: deck, catalog: [energy])
        #expect(!(issues.contains(where: {
            if case .tooManyCopies = $0 { return true }
            return false
        })))
    }

    @Test
    func test_specialEnergy_limitedToFour() {
        let special = TestCardFactory.make(.init(
            id: "se1", name: "SpecialEnergy", cardType: .energy, energyKind: .special
        ))
        let deck = Deck(name: "X", cards: [deckCard(special, quantity: 5)])
        let issues = useCase.execute(deck: deck, catalog: [special])
        #expect(issues.contains(where: {
            if case let .tooManyCopies(_, quantity, maximum) = $0 {
                return quantity == 5 && maximum == 4
            }
            return false
        }))
    }

    @Test
    func test_aceSpec_maxOne() {
        let ace = TestCardFactory.make(.init(
            id: "a1", name: "Ace", cardType: .trainer,
            ruleMarks: [.aceSpec],
            trainerSubtype: .item
        ))
        let deck = Deck(name: "X", cards: [deckCard(ace, quantity: 2)])
        let issues = useCase.execute(deck: deck, catalog: [ace])
        #expect(issues.contains(DeckValidationIssue.tooManyAceSpec(quantity: 2, maximum: 1)))
    }

    @Test
    func test_radiant_maxOne() {
        let rad = TestCardFactory.make(.init(id: "r1", name: "Rad", ruleMarks: [.radiant]))
        let deck = Deck(name: "X", cards: [deckCard(rad, quantity: 2)])
        let issues = useCase.execute(deck: deck, catalog: [rad])
        #expect(issues.contains(DeckValidationIssue.tooManyRadiant(quantity: 2, maximum: 1)))
    }

    @Test
    func test_unresolvedVariant_flagged() {
        let pokemon = TestCardFactory.make(.init(id: "p1", name: "X"))
        let unresolved = DeckCard(
            variantID: "missing-id", functionalCardID: "fn", deckLimitID: "dl",
            section: .pokemon, quantity: 1
        )
        let deck = Deck(name: "X", cards: [deckCard(pokemon, quantity: 59), unresolved])
        let issues = useCase.execute(deck: deck, catalog: [pokemon])
        #expect(issues.contains(DeckValidationIssue.unresolvedVariant(variantID: "missing-id")))
    }

    @Test
    func test_illegalInStandard_flagged() {
        let illegal = TestCardFactory.make(.init(
            id: "old1", name: "Old", regulationMark: "E"
        ))
        let deck = Deck(name: "Old", cards: [deckCard(illegal, quantity: 4)])
        let issues = useCase.execute(deck: deck, catalog: [illegal], format: .standard)
        #expect(issues.contains(where: {
            if case let .illegalInFormat(name, mark) = $0 {
                return name == "Old" && mark == "E"
            }
            return false
        }))
    }

    @Test
    func test_illegalInExpanded_notFlagged() {
        let illegal = TestCardFactory.make(.init(
            id: "old1", name: "Old", regulationMark: "E"
        ))
        let deck = Deck(name: "Old", cards: [deckCard(illegal, quantity: 4)])
        let issues = useCase.execute(deck: deck, catalog: [illegal], format: .expanded)
        #expect(!(issues.contains(where: {
            if case .illegalInFormat = $0 { return true }
            return false
        })))
    }

    @Test
    func test_preExpandedCard_flaggedInExpanded() {
        let illegal = TestCardFactory.make(.init(
            id: "base1-1", name: "Base Era", setCode: "base1", regulationMark: nil
        ))
        let deck = Deck(name: "Old", cards: [deckCard(illegal, quantity: 4)])
        let issues = useCase.execute(deck: deck, catalog: [illegal], format: .expanded)
        #expect(issues.contains(where: {
            if case .illegalInFormat = $0 { return true }
            return false
        }))
    }

    @Test
    func test_expandedEraCardWithoutMark_notFlaggedInExpanded() {
        let legal = TestCardFactory.make(.init(
            id: "bw7-1", name: "Expanded Era", setCode: "bw7", regulationMark: nil
        ))
        let deck = Deck(name: "Expanded", cards: [deckCard(legal, quantity: 4)])
        let issues = useCase.execute(deck: deck, catalog: [legal], format: .expanded)
        #expect(!(issues.contains(where: {
            if case .illegalInFormat = $0 { return true }
            return false
        })))
    }

    @Test
    func test_bannedCard_flaggedInExpanded() {
        let banned = TestCardFactory.make(.init(
            id: "bw7-2", name: "Banned Card", setCode: "bw7", setAbbreviation: "PLS",
            regulationMark: nil
        ))
        let banLists = FormatBanLists(expanded: FormatBanList(entries: [
            FormatBanList.Entry(cardName: "Banned Card", setAbbreviation: "PLS")
        ]))
        let deck = Deck(name: "Banned", cards: [deckCard(banned, quantity: 4)])
        let issues = ValidateDeckUseCase(banLists: banLists)
            .execute(deck: deck, catalog: [banned], format: .expanded)
        #expect(issues.contains(where: {
            if case .illegalInFormat = $0 { return true }
            return false
        }))
    }
}

extension ValidateDeckUseCaseTests {
    @Test
    func test_extremeQuantities_saturateInsteadOfTrapping() {
        let ace = TestCardFactory.make(.init(id: "a1", name: "Ace", ruleMarks: [.aceSpec]))
        let radiant = TestCardFactory.make(.init(id: "r1", name: "Rad", ruleMarks: [.radiant]))
        func row(_ card: PokemonCard) -> DeckCard {
            DeckCard(
                variantID: card.id, functionalCardID: card.identity.functionalCardID,
                deckLimitID: card.identity.deckLimitID, section: .pokemon, quantity: Int.max
            )
        }
        let deck = Deck(name: "Hostile", cards: [row(ace), row(ace), row(radiant), row(radiant)])
        let issues = ValidateDeckUseCase().execute(deck: deck, catalog: [ace, radiant])
        #expect(issues.contains(.invalidTotalCards(current: Int.max, expected: 60)))
        #expect(issues.contains(.tooManyAceSpec(quantity: Int.max, maximum: 1)))
        #expect(issues.contains(.tooManyRadiant(quantity: Int.max, maximum: 1)))
        #expect(issues.contains {
            if case let .tooManyCopies(_, quantity, _) = $0 { return quantity == Int.max }
            return false
        })
    }
}
