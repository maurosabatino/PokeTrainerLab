import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class DetectDeckRotationUseCaseTests {
    private let useCase = DetectDeckRotationUseCase()

    private func deckCard(_ card: PokemonCard, quantity: Int = 1) -> DeckCard {
        DeckCard(variantID: card.id, functionalCardID: card.identity.functionalCardID,
                 deckLimitID: card.identity.deckLimitID, section: .pokemon, quantity: quantity)
    }

    @Test
    func test_flagsRotatedCard() {
        let old = TestCardFactory.make(.init(id: "o1", name: "Old", regulationMark: "E"))
        let deck = Deck(name: "X", cards: [deckCard(old, quantity: 4)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["o1": old])
        #expect((report.alerts.count) == 1)
        #expect((report.alerts.first?.severity) == .rotated)
        #expect(report.hasBlockingIssues)
    }

    @Test
    func test_flagsRotatingSoonCardWhenMarkInRotatingSet() {
        let legal = TestCardFactory.make(.init(id: "h1", name: "Hcard", regulationMark: "H"))
        let deck = Deck(name: "X", cards: [deckCard(legal, quantity: 4)])
        let report = useCase.execute(
            deck: deck,
            cardsByVariantID: ["h1": legal],
            rotatingSoonMarks: ["H"]
        )
        #expect((report.alerts.first?.severity) == .rotatingSoon)
        #expect(!(report.hasBlockingIssues))
        #expect((report.rotatingSoonCount) == 1)
    }

    @Test
    func test_forecastUsesEquivalentReprintsAndFlagsAllAffectedPrintings() {
        let first = TestCardFactory.make(.init(id: "h1", name: "Example", functionalCardID: "one", regulationMark: "H"))
        let second = TestCardFactory.make(.init(id: "h2", name: "Example", functionalCardID: "one", regulationMark: "H"))
        let unrelated = TestCardFactory.make(.init(id: "j1", name: "Example", functionalCardID: "two", regulationMark: "J"))
        let reprint = TestCardFactory.make(.init(id: "j2", name: "Example", functionalCardID: "one", regulationMark: "J"))
        let deck = Deck(name: "Test", cards: [deckCard(first), deckCard(second)])
        let printingByID = [first.id: first, second.id: second]
        let atRisk = useCase.execute(deck: deck, cardsByVariantID: printingByID, rotatingSoonMarks: ["H"], catalog: [unrelated])
        let resilient = useCase.execute(deck: deck, cardsByVariantID: printingByID, rotatingSoonMarks: ["H"], catalog: [reprint])

        #expect(Set(atRisk.alerts.map(\.variantID)) == [first.id, second.id])
        #expect(resilient.alerts.isEmpty)
    }

    @Test
    func test_basicEnergyExempt() {
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Energy", cardType: .energy, regulationMark: nil, energyKind: .basic
        ))
        let deck = Deck(name: "X", cards: [deckCard(energy, quantity: 4)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["e1": energy])
        #expect(report.alerts.isEmpty)
    }

    @Test
    func test_nonStandardFormat_returnsEmptyReport() {
        let old = TestCardFactory.make(.init(id: "o1", name: "Old", regulationMark: "E"))
        let deck = Deck(name: "X", cards: [deckCard(old, quantity: 4)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["o1": old], format: .expanded)
        #expect(report.alerts.isEmpty)
    }

    @Test
    func test_dedupedByDeckLimitID() {
        let cardA = TestCardFactory.make(.init(id: "a1", name: "Old", regulationMark: "E"))
        let cardB = TestCardFactory.make(.init(
            id: "a2", name: "Old", regulationMark: "E",
            foil: CardFoil(type: "reverse", mask: "reverse")
        ))
        let deck = Deck(name: "X", cards: [deckCard(cardA, quantity: 1), deckCard(cardB, quantity: 1)])
        let report = useCase.execute(deck: deck, cardsByVariantID: ["a1": cardA, "a2": cardB])
        // Same deckLimitID — single alert.
        #expect((report.alerts.count) == 1)
    }
}
