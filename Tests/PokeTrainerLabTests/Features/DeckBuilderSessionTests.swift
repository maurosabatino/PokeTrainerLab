import Foundation
import PokeTrainerLabData
import PokeTrainerLabDomain
import Testing
@testable import PokeTrainerLab

@MainActor
struct DeckBuilderSessionTests {
    private actor RecordingRepository: DeckRepository {
        var stored: Deck
        private(set) var writes = 0
        init(_ deck: Deck) { stored = deck }
        func decks() async throws -> [Deck] { [stored] }
        func deck(id: Deck.ID) async throws -> Deck? { stored.id == id ? stored : nil }
        func save(_ deck: Deck) async throws { writes += 1; stored = deck }
        func delete(id: Deck.ID) async throws {}
        func externalUpdate(_ deck: Deck) { stored = deck }
    }

    private func fixture() throws -> (DeckDetailViewModel, RecordingRepository, Deck) {
        let entry = DeckCard(variantID: "qa", functionalCardID: "qa", deckLimitID: "qa", section: .pokemon, quantity: 3)
        let deck = Deck(name: "Imported", cards: [entry])
        let repository = RecordingRepository(deck)
        let database = try AppDatabase.inMemory()
        let vm = DeckDetailViewModel(deck: deck, cardRepository: database.cardRepository, deckRepository: repository)
        return (vm, repository, deck)
    }

    @Test func cancelNeverPersistsDraft() async throws {
        let (vm, repository, deck) = try fixture()
        vm.beginEditing()
        await vm.decrement(deck.cards[0])
        #expect(vm.deck.totalCardsCount == 2)
        #expect(vm.committedDeck == deck)
        #expect(await repository.writes == 0)
        vm.cancelEditing()
        #expect(vm.deck == deck)
        #expect(!vm.isEditing)
        #expect(await repository.writes == 0)
    }

    @Test func donePersistsOnceAndPublishesCommittedDeck() async throws {
        let (vm, repository, deck) = try fixture()
        vm.beginEditing()
        await vm.decrement(deck.cards[0])
        await vm.decrement(vm.deck.cards[0])
        #expect(await repository.writes == 0)
        await vm.finishEditing()
        #expect(await repository.writes == 1)
        #expect(vm.committedDeck.totalCardsCount == 1)
        #expect(!vm.isEditing)
    }

    @Test func concurrentChangePreservesOtherVersionAndDraft() async throws {
        let (vm, repository, deck) = try fixture()
        vm.beginEditing()
        await vm.decrement(deck.cards[0])
        var changed = deck
        changed.name = "Updated elsewhere"
        await repository.externalUpdate(changed)
        await vm.finishEditing()
        #expect(await repository.writes == 0)
        #expect(vm.isEditing)
        #expect(vm.deck.totalCardsCount == 2)
        #expect(vm.editMessage != nil)
        #expect(try await repository.deck(id: deck.id) == changed)
    }
}
