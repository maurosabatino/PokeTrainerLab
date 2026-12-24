import Foundation
import Testing
@testable import PokeTrainerLabDomain

struct ReplaceDeckPrintingUseCaseTests {
    private let useCase = ReplaceDeckPrintingUseCase()

    private func card(_ id: String, family: String = "same", language: CardLanguage = .english) -> PokemonCard {
        TestCardFactory.make(.init(id: id, name: "Dreepy", setCode: id, language: language, archetypeID: family))
    }

    private func entry(_ card: PokemonCard, quantity: Int) -> DeckCard {
        DeckCard(variantID: card.id, functionalCardID: card.identity.functionalCardID,
                 deckLimitID: card.identity.deckLimitID, section: .pokemon, quantity: quantity)
    }

    @Test func partialReplacementMergesExistingTargetWithoutChangingTotal() throws {
        let source = card("source"), target = card("target")
        let a = entry(source, quantity: 3), b = entry(target, quantity: 1)
        let original = Deck(name: "Imported", cards: [a, b])
        let catalog = [source, target]
        let legality = DeckPrintingLegality(format: .standard, catalog: catalog)
        guard case let .updated(draft) = useCase.execute(deck: original, sourceID: a.id, targetID: target.id,
                                                        quantity: 2, catalog: catalog, legality: legality) else {
            Issue.record("Expected replacement"); return
        }
        #expect(draft.totalCardsCount == 4)
        #expect(draft.cards.first(where: { $0.id == a.id })?.quantity == 1)
        #expect(draft.cards.first(where: { $0.id == b.id })?.quantity == 3)
        #expect(original.cards[0].quantity == 3)
        #expect(draft.id == original.id)
    }

    @Test func candidatesExcludeSameNameDifferentMechanicsAndAsianPrintingsAndCountFreeExactCopies() {
        let source = card("source"), target = card("target"), wrong = card("wrong", family: "different")
        let japanese = card("jp", language: .japanese), unowned = card("unowned")
        let catalog = [source, target, wrong, japanese, unowned]
        let current = entry(source, quantity: 2)
        let deck = Deck(name: "Imported", cards: [current, entry(target, quantity: 1)])
        let legality = DeckPrintingLegality(format: .standard, catalog: catalog)
        let ownership = [target.id: CardOwnership(variantID: target.id, copiesCount: 3)]
        let loan = CardLoan(direction: .lentOut, variantID: target.id, deckLimitID: target.identity.deckLimitID,
                            cardName: target.name, quantity: 1, counterparty: "test")
        let candidates = useCase.candidates(for: current, in: deck, catalog: catalog, ownership: ownership,
                                            loans: [loan], legality: legality)
        #expect(candidates.map(\.id) == [target.id, unowned.id])
        #expect(candidates.first?.availableOwnedCopies == 1)
        #expect(candidates.first?.copiesInDeck == 1)
        #expect(candidates.last?.availableOwnedCopies == 0)
        #expect(useCase.execute(deck: deck, sourceID: current.id, targetID: wrong.id, quantity: 1,
                                catalog: catalog, legality: legality) == .ineligiblePrinting)
        #expect(useCase.execute(deck: deck, sourceID: current.id, targetID: japanese.id, quantity: 1,
                                catalog: catalog, legality: legality) == .ineligiblePrinting)
        #expect(useCase.execute(deck: deck, sourceID: current.id, targetID: target.id, quantity: 3,
                                catalog: catalog, legality: legality) == .invalidQuantity)
    }

    @Test func equivalentPrintingsUseInjectedRegionalPolicy() {
        let source = card("source", language: .japanese), target = card("target", language: .japanese)
        let row = entry(source, quantity: 2), deck = Deck(name: "Regional", cards: [row])
        let catalog = [source, target]
        let europe = DeckPrintingLegality(format: .standard, catalog: catalog)
        let japan = DeckPrintingLegality(format: .standard, catalog: catalog, languagePolicy: DeckLanguagePolicy(allowedLanguageCodes: ["ja"]))
        #expect(useCase.candidates(for: row, in: deck, catalog: catalog, ownership: nil, legality: europe).isEmpty)
        #expect(useCase.candidates(for: row, in: deck, catalog: catalog, ownership: nil, legality: japan).map(\.id) == [target.id])
    }

    @Test func distinctCopyLimitGroupBoundsReplacementBeforeSelection() {
        let source = card("source")
        let target = TestCardFactory.make(.init(id: "target", name: "Dreepy", setCode: "target", deckLimitID: "legacy-name-key", archetypeID: "same"))
        let row = entry(source, quantity: 3), deck = Deck(name: "Imported", cards: [row, entry(target, quantity: 3)])
        let catalog = [source, target]
        let legality = DeckPrintingLegality(format: .standard, catalog: catalog)
        #expect(useCase.candidates(for: row, in: deck, catalog: catalog, ownership: nil, legality: legality).first?.maximumQuantity == 1)
        #expect(useCase.execute(deck: deck, sourceID: row.id, targetID: target.id, quantity: 2, catalog: catalog, legality: legality) == .copyLimitReached)
    }

    @Test func fullReplacementRemovesSourceAndPreservesUnresolvedImports() {
        let source = card("source"), target = card("target")
        let row = entry(source, quantity: 4)
        let deck = Deck(name: "Imported", cards: [row])
        let catalog = [source, target]
        let legality = DeckPrintingLegality(format: .standard, catalog: catalog)
        guard case let .updated(draft) = useCase.execute(deck: deck, sourceID: row.id, targetID: target.id,
                                                        quantity: 4, catalog: catalog, legality: legality) else {
            Issue.record("Expected replacement"); return
        }
        #expect(draft.cards.count == 1)
        #expect(draft.cards.first?.variantID == target.id)
        #expect(draft.totalCardsCount == 4)
        #expect(draft.unresolvedImportLines == deck.unresolvedImportLines)
    }
}

struct DeckEditingSessionTests {
    @Test func retainsOriginalAndRejectsDifferentDeckIdentity() {
        let original = Deck(name: "Original")
        var session = DeckEditingSession(deck: original)
        #expect(!session.hasChanges)
        let acceptedOther = session.update(Deck(name: "Other"))
        #expect(!acceptedOther)
        #expect(session.draft == original)
        var changed = original
        changed.name = "Draft"
        let acceptedDraft = session.update(changed)
        #expect(acceptedDraft)
        #expect(session.hasChanges)
        #expect(session.original == original)
        #expect(session.draft == changed)
    }
}
