import Foundation
import Testing
@testable import PokeTrainerLabDomain

@Suite(.serialized)
final class EditDeckCardsUseCaseTests {
    private let useCase = EditDeckCardsUseCase()

    // MARK: - Fixtures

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

    private func updatedDeck(from result: DeckEditResult) -> Deck? {
        guard case let .updated(deck) = result else { return nil }
        return deck
    }

    // MARK: - Add

    @Test
    func test_addNewCard_appendsRowWithQuantityOne() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Empty")

        let result = useCase.execute(deck: deck, edit: .add(card: card), catalog: [card])

        let updated = updatedDeck(from: result)
        #expect((updated?.cards.count) == 1)
        #expect((updated?.cards.first?.variantID) == "p1")
        #expect((updated?.cards.first?.quantity) == 1)
        #expect((updated?.cards.first?.section) == .pokemon)
        #expect((updated?.cards.first?.deckLimitID) == (card.identity.deckLimitID))
    }

    @Test
    func test_addExistingPrinting_incrementsSameRow() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 2)])

        let result = useCase.execute(deck: deck, edit: .add(card: card), catalog: [card])

        let updated = updatedDeck(from: result)
        #expect((updated?.cards.count) == 1)
        #expect((updated?.cards.first?.quantity) == 3)
    }

    @Test
    func test_addUpToLimit_thenNextCopyIsRejected() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        var deck = Deck(name: "Test")

        for _ in 1...4 {
            let result = useCase.execute(deck: deck, edit: .add(card: card), catalog: [card])
            deck = updatedDeck(from: result) ?? deck
        }
        #expect((deck.cards.first?.quantity) == 4)
        #expect(!(useCase.canAddCopy(of: card, to: deck)))

        let rejected = useCase.execute(deck: deck, edit: .add(card: card), catalog: [card])
        #expect(rejected == .copyLimitReached(deckLimitID: card.identity.deckLimitID, maximum: 4))
    }

    @Test
    func test_addEquivalentPrinting_sumsCopiesByDeckLimitID() {
        // Two printings of the same card: 3 + 1 already reaches the limit.
        let first = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let second = TestCardFactory.make(.init(id: "p2", name: "Dreepy"))
        #expect((first.identity.deckLimitID) == (second.identity.deckLimitID))
        let deck = Deck(
            name: "Test",
            cards: [deckCard(first, quantity: 3), deckCard(second, quantity: 1)]
        )

        let result = useCase.execute(
            deck: deck,
            edit: .add(card: second),
            catalog: [first, second]
        )

        #expect(result == .copyLimitReached(deckLimitID: first.identity.deckLimitID, maximum: 4))
        #expect((useCase.copiesInDeck(deck, deckLimitID: first.identity.deckLimitID)) == 4)
    }

    @Test
    func test_invalidNegativePrintingNeverOffsetsCopyLimit() {
        let first = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let second = TestCardFactory.make(.init(id: "p2", name: "Dreepy"))
        let deck = Deck(name: "Test", cards: [deckCard(first, quantity: 4), deckCard(second, quantity: -9)])

        #expect((useCase.copiesInDeck(deck, deckLimitID: first.identity.deckLimitID)) == 4)
        #expect(!(useCase.canAddCopy(of: second, to: deck)))
        #expect((useCase.execute(deck: deck, edit: .setQuantity(variantID: second.id, quantity: 1), catalog: [first, second])) == .copyLimitReached(deckLimitID: first.identity.deckLimitID, maximum: 4))
    }

    @Test
    func test_addBasicEnergy_beyondFourIsAllowed() {
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Basic Darkness Energy", cardType: .energy, energyKind: .basic
        ))
        let deck = Deck(name: "Test", cards: [deckCard(energy, quantity: 12)])

        #expect(useCase.canAddCopy(of: energy, to: deck))
        let result = useCase.execute(deck: deck, edit: .add(card: energy), catalog: [energy])

        #expect((updatedDeck(from: result)?.cards.first?.quantity) == 13)
        #expect((updatedDeck(from: result)?.cards.first?.section) == .energy)
    }

    @Test
    func test_addSpecialEnergy_isCopyLimited() {
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Special Energy", cardType: .energy, energyKind: .special
        ))
        let deck = Deck(name: "Test", cards: [deckCard(energy, quantity: 4)])

        let result = useCase.execute(deck: deck, edit: .add(card: energy), catalog: [energy])

        #expect(result == .copyLimitReached(deckLimitID: energy.identity.deckLimitID, maximum: 4))
    }

    // MARK: - Language policy

    @Test
    func testCustomLanguagePolicyControlsAddingCardsAndUIQueries() throws {
        let useCase = EditDeckCardsUseCase(languagePolicy: DeckLanguagePolicy(allowedLanguageCodes: ["ja"]))
        let japanese = TestCardFactory.make(.init(id: "jp", name: "Dreepy", language: .japanese))
        let italian = TestCardFactory.make(.init(id: "it", name: "Dreepy", language: .italian))
        let deck = Deck(name: "Test")
        let catalog = [japanese, italian]

        #expect(useCase.canAddCopy(of: japanese, to: deck))
        #expect(!useCase.canAddCopy(of: italian, to: deck))
        let allowed = useCase.execute(deck: deck, edit: .add(card: japanese), catalog: catalog)
        let updated = try #require(updatedDeck(from: allowed))
        #expect(updated.cards.count == 1)
        #expect(updated.cards.first?.variantID == japanese.id)
        #expect(updated.cards.first?.quantity == 1)

        let rejected = useCase.execute(deck: deck, edit: .add(card: italian), catalog: catalog)
        #expect(rejected == .unsupportedCatalog(variantID: italian.id))
    }

    @Test
    func testCustomLanguagePolicyControlsQuantityIncreases() throws {
        let useCase = EditDeckCardsUseCase(languagePolicy: DeckLanguagePolicy(allowedLanguageCodes: ["ja"]))
        let japanese = TestCardFactory.make(.init(id: "jp", name: "Dreepy", language: .japanese))
        let italian = TestCardFactory.make(.init(id: "it", name: "Pikachu", language: .italian))
        let japaneseRow = deckCard(japanese, quantity: 1)
        let italianRow = deckCard(italian, quantity: 1)
        let deck = Deck(name: "Existing", cards: [japaneseRow, italianRow])
        let catalog = [japanese, italian]

        #expect(useCase.canIncrement(japaneseRow, in: deck, catalog: catalog))
        #expect(!useCase.canIncrement(italianRow, in: deck, catalog: catalog))
        let allowed = useCase.execute(deck: deck, edit: .setQuantity(variantID: japanese.id, quantity: 2), catalog: catalog)
        let updated = try #require(updatedDeck(from: allowed))
        #expect(updated.cards.first(where: { $0.variantID == japanese.id })?.quantity == 2)
        let rejected = useCase.execute(deck: deck, edit: .setQuantity(variantID: italian.id, quantity: 2), catalog: catalog)
        #expect(rejected == .unsupportedCatalog(variantID: italian.id))

        let beyondLimit = useCase.execute(deck: deck, edit: .setQuantity(variantID: japanese.id, quantity: 5), catalog: catalog)
        #expect(beyondLimit == .copyLimitReached(deckLimitID: japanese.identity.deckLimitID, maximum: 4))
    }

    @Test
    func testCustomLanguagePolicyAllowsReducingOrRemovingDisallowedRows() throws {
        let useCase = EditDeckCardsUseCase(languagePolicy: DeckLanguagePolicy(allowedLanguageCodes: ["ja"]))
        let italian = TestCardFactory.make(.init(id: "it", name: "Dreepy", language: .italian))
        let deck = Deck(name: "Existing", cards: [deckCard(italian, quantity: 2)])

        let decreased = useCase.execute(deck: deck, edit: .setQuantity(variantID: italian.id, quantity: 1), catalog: [italian])
        let updated = try #require(updatedDeck(from: decreased))
        #expect(updated.cards.first?.quantity == 1)

        let zero = useCase.execute(deck: deck, edit: .setQuantity(variantID: italian.id, quantity: 0), catalog: [italian])
        #expect(updatedDeck(from: zero)?.cards.isEmpty == true)
        let removed = useCase.execute(deck: deck, edit: .remove(variantID: italian.id), catalog: [italian])
        #expect(updatedDeck(from: removed)?.cards.isEmpty == true)
    }

    // MARK: - Set quantity

    @Test
    func test_setQuantity_updatesRow() {
        let card = TestCardFactory.make(.init(id: "t1", name: "Poffin", cardType: .trainer))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 1)])

        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: card.id, quantity: 4),
            catalog: [card]
        )

        #expect((updatedDeck(from: result)?.cards.first?.quantity) == 4)
    }

    @Test
    func test_setQuantityBeyondLimit_isRejected() {
        let card = TestCardFactory.make(.init(id: "t1", name: "Poffin", cardType: .trainer))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 3)])

        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: card.id, quantity: 5),
            catalog: [card]
        )

        #expect(result == .copyLimitReached(deckLimitID: card.identity.deckLimitID, maximum: 4))
    }

    @Test
    func test_setQuantityBeyondLimitAcrossPrintings_isRejected() {
        let first = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let second = TestCardFactory.make(.init(id: "p2", name: "Dreepy"))
        let deck = Deck(
            name: "Test",
            cards: [deckCard(first, quantity: 2), deckCard(second, quantity: 2)]
        )

        // Raising one printing to 3 would make 5 copies in total.
        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: first.id, quantity: 3),
            catalog: [first, second]
        )

        #expect(result == .copyLimitReached(deckLimitID: first.identity.deckLimitID, maximum: 4))
    }

    @Test
    func test_setQuantityBasicEnergy_beyondFourIsAllowed() {
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Basic Darkness Energy", cardType: .energy, energyKind: .basic
        ))
        let deck = Deck(name: "Test", cards: [deckCard(energy, quantity: 4)])

        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: energy.id, quantity: 14),
            catalog: [energy]
        )

        #expect((updatedDeck(from: result)?.cards.first?.quantity) == 14)
    }

    @Test
    func test_decrementToZero_removesRow() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 1)])

        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: card.id, quantity: 0),
            catalog: [card]
        )

        #expect((updatedDeck(from: result)?.cards.count) == 0)
    }

    @Test
    func test_setQuantityNegative_removesRow() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 2)])

        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: card.id, quantity: -1),
            catalog: [card]
        )

        #expect((updatedDeck(from: result)?.cards.count) == 0)
    }

    @Test
    func test_setQuantityForMissingCard_doesNotCrash() {
        let deck = Deck(name: "Test")

        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: "missing", quantity: 2),
            catalog: []
        )

        #expect(result == .cardNotInDeck(variantID: "missing"))
    }

    @Test
    func test_decrementAlwaysAllowed_evenAboveLimit() {
        // Imported decks can already be over the limit; editing must let
        // the user walk back down.
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 6)])

        let result = useCase.execute(
            deck: deck,
            edit: .setQuantity(variantID: card.id, quantity: 5),
            catalog: [card]
        )

        #expect((updatedDeck(from: result)?.cards.first?.quantity) == 5)
        #expect(!(useCase.canIncrement(deck.cards[0], in: deck, catalog: [card])))
    }

    // MARK: - Remove

    @Test
    func test_removeExistingCard_removesRow() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let other = TestCardFactory.make(.init(id: "p2", name: "Dragapult"))
        let deck = Deck(
            name: "Test",
            cards: [deckCard(card, quantity: 4), deckCard(other, quantity: 2)]
        )

        let result = useCase.execute(
            deck: deck,
            edit: .remove(variantID: card.id),
            catalog: [card, other]
        )

        let updated = updatedDeck(from: result)
        #expect((updated?.cards.count) == 1)
        #expect((updated?.cards.first?.variantID) == (other.id))
    }

    @Test
    func test_removeMissingCard_doesNotCrash() {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 1)])

        let result = useCase.execute(
            deck: deck,
            edit: .remove(variantID: "missing"),
            catalog: [card]
        )

        #expect(result == .cardNotInDeck(variantID: "missing"))
    }

    // MARK: - Persistence

    @Test
    func test_executeWithRepository_persistsUpdatedDeck() async throws {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Test")
        let repository = FakeDeckRepository(initial: [deck])

        let result = try await useCase.execute(
            deck: deck,
            edit: .add(card: card),
            catalog: [card],
            repository: repository
        )

        let saved = try await repository.deck(id: deck.id)
        #expect(saved == updatedDeck(from: result))
        #expect((saved?.cards.first?.quantity) == 1)
    }

    @Test
    func staleEditorCannotOverwriteRemoteDeck() async throws {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let original = Deck(name: "Original")
        var remote = original
        remote.name = "Remote edit"
        let repository = FakeDeckRepository(initial: [remote])
        await #expect(throws: DeckRepositoryConflict.self) {
            _ = try await useCase.execute(deck: original, edit: .add(card: card),
                                          catalog: [card], repository: repository)
        }
        #expect(try await repository.deck(id: original.id) == remote)
    }

    @Test
    func test_executeWithRepository_rejectedEditDoesNotPersist() async throws {
        let card = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        let deck = Deck(name: "Test", cards: [deckCard(card, quantity: 4)])
        let repository = FakeDeckRepository(initial: [deck])

        let result = try await useCase.execute(
            deck: deck,
            edit: .add(card: card),
            catalog: [card],
            repository: repository
        )

        #expect(result == .copyLimitReached(deckLimitID: card.identity.deckLimitID, maximum: 4))
        let saved = try await repository.deck(id: deck.id)
        #expect(saved == deck)
        let saveCount = await repository.saveCount
        #expect(saveCount == 0)
    }
}

/// In-memory `DeckRepository` double: `save` is an upsert keyed by deck id,
/// mirroring `FileDeckRepository` semantics without touching disk.
private actor FakeDeckRepository: DeckRepository {
    private var storage: [Deck.ID: Deck]
    private(set) var saveCount = 0

    init(initial: [Deck] = []) {
        storage = Dictionary(uniqueKeysWithValues: initial.map { ($0.id, $0) })
    }

    func decks() async throws -> [Deck] {
        Array(storage.values)
    }

    func deck(id: Deck.ID) async throws -> Deck? {
        storage[id]
    }

    func save(_ deck: Deck) async throws {
        saveCount += 1
        storage[deck.id] = deck
    }

    func delete(id: Deck.ID) async throws {
        storage[id] = nil
    }
}

extension EditDeckCardsUseCaseTests {
    @Test
    func test_extremeQuantities_saturateInsteadOfTrapping() {
        let energy = TestCardFactory.make(.init(
            id: "e1", name: "Energy", cardType: .energy, energyKind: .basic
        ))
        let pokemon = TestCardFactory.make(.init(id: "p1", name: "Dreepy"))
        func row(_ card: PokemonCard, _ quantity: Int) -> DeckCard {
            DeckCard(
                variantID: card.id, functionalCardID: card.identity.functionalCardID,
                deckLimitID: card.identity.deckLimitID, section: .energy, quantity: quantity
            )
        }
        let useCase = EditDeckCardsUseCase()
        let energyDeck = Deck(name: "Hostile", cards: [row(energy, Int.max), row(energy, Int.max)])
        #expect((useCase.copiesInDeck(energyDeck, deckLimitID: energy.identity.deckLimitID)) == (Int.max))
        // Unlimited basic Energy: incrementing Int.max saturates.
        let added = useCase.execute(deck: energyDeck, edit: .add(card: energy), catalog: [energy])
        guard case let .updated(updated) = added else {
            Issue.record(Comment(rawValue: "expected updated deck, got \(added)"))
            return
        }
        #expect((updated.cards.first?.quantity) == (Int.max))

        // Delta from a negative stored quantity to Int.max must not trap.
        let negativeDeck = Deck(name: "Hostile", cards: [row(pokemon, Int.min)])
        let rejected = useCase.execute(
            deck: negativeDeck,
            edit: .setQuantity(variantID: pokemon.id, quantity: Int.max),
            catalog: [pokemon]
        )
        guard case .copyLimitReached = rejected else {
            Issue.record(Comment(rawValue: "expected copyLimitReached, got \(rejected)"))
            return
        }
    }
}
