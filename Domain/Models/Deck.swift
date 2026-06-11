import Foundation

struct Deck: Identifiable, Hashable, Codable {
    let id: UUID
    var name: String
    var cards: [DeckCard]

    var unresolvedImportLines: [DeckImportLine]

    init(
        id: UUID = UUID(),
        name: String,
        cards: [DeckCard] = [],
        unresolvedImportLines: [DeckImportLine] = []
    ) {
        self.id = id
        self.name = name
        self.cards = cards
        self.unresolvedImportLines = unresolvedImportLines
    }

    var totalCardsCount: Int {
        cards.reduce(0) { partialResult, deckCard in
            partialResult + deckCard.quantity
        }
    }

    var pokemonCount: Int {
        countCards(in: .pokemon)
    }

    var trainerCount: Int {
        countCards(in: .trainer)
    }

    var energyCount: Int {
        countCards(in: .energy)
    }

    private func countCards(in section: DeckSection) -> Int {
        cards
            .filter { $0.section == section }
            .reduce(0) { partialResult, deckCard in
                partialResult + deckCard.quantity
            }
    }
}
