import Foundation
import Observation

@MainActor
@Observable
final class ProfileStore {
    var profile: LocalProfile

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let fileURL: URL

    init(profile: LocalProfile? = nil) {
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let supportURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folderURL = supportURL.appending(path: "PokemonDecks", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        fileURL = folderURL.appending(path: "profile.json")

        if let profile {
            self.profile = profile
        } else if let data = try? Data(contentsOf: fileURL),
                  let decoded = try? decoder.decode(LocalProfile.self, from: data) {
            self.profile = decoded
        } else {
            self.profile = .sample
        }
    }

    func save() {
        guard let data = try? encoder.encode(profile) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }

    func createDeck(named name: String, notes: String = "") {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        profile.decks.insert(Deck(name: trimmed, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)), at: 0)
        save()
    }

    func deleteDecks(at offsets: IndexSet) {
        profile.decks.remove(atOffsets: offsets)
        save()
    }

    func update(deck: Deck) {
        guard let index = profile.decks.firstIndex(where: { $0.id == deck.id }) else { return }
        var changed = deck
        changed.updatedAt = .now
        profile.decks[index] = changed
        save()
    }

    func add(card: PokemonCard, quantity: Int, to deckID: Deck.ID) {
        guard let deckIndex = profile.decks.firstIndex(where: { $0.id == deckID }) else { return }
        var deck = profile.decks[deckIndex]
        if let cardIndex = deck.cards.firstIndex(where: { $0.card.id == card.id }) {
            deck.cards[cardIndex].quantity += quantity
        } else {
            deck.cards.append(DeckCard(card: card, quantity: quantity))
        }
        deck.cards.sort { $0.card.name < $1.card.name }
        update(deck: deck)
    }

    func remove(cardID: PokemonCard.ID, from deckID: Deck.ID) {
        guard let deckIndex = profile.decks.firstIndex(where: { $0.id == deckID }) else { return }
        var deck = profile.decks[deckIndex]
        deck.cards.removeAll { $0.card.id == cardID }
        update(deck: deck)
    }

    func setQuantity(cardID: PokemonCard.ID, quantity: Int, in deckID: Deck.ID) {
        guard let deckIndex = profile.decks.firstIndex(where: { $0.id == deckID }) else { return }
        var deck = profile.decks[deckIndex]
        guard let cardIndex = deck.cards.firstIndex(where: { $0.card.id == cardID }) else { return }
        if quantity <= 0 {
            deck.cards.remove(at: cardIndex)
        } else {
            deck.cards[cardIndex].quantity = quantity
        }
        update(deck: deck)
    }
}
