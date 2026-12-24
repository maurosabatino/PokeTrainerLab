import Foundation

/// How much a card identity matters competitively: which decks play it and
/// the largest copy count any single deck needs (not the sum across decks,
/// matching the shopping-list rule).
public struct CompetitiveRelevance: Sendable, Hashable, Codable {
    public let deckLimitID: String
    public let requiredCopies: Int
    public let deckNames: [String]

    public init(deckLimitID: String, requiredCopies: Int, deckNames: [String]) {
        self.deckLimitID = deckLimitID
        self.requiredCopies = requiredCopies
        self.deckNames = deckNames
    }
}

/// Competitive relevance of every card identity played by the user's decks,
/// keyed by `deckLimitID` so any printing of a played card counts.
public struct ComputeCompetitiveRelevanceUseCase: Sendable {
    public init() {}

    public func execute(decks: [Deck]) -> [String: CompetitiveRelevance] {
        var requiredByID: [String: Int] = [:]
        var namesByID: [String: [String]] = [:]
        for deck in decks {
            var copiesInDeck: [String: Int] = [:]
            for card in deck.cards {
                copiesInDeck[card.deckLimitID, default: 0] += card.quantity
            }
            for (deckLimitID, copies) in copiesInDeck {
                requiredByID[deckLimitID] = max(requiredByID[deckLimitID] ?? 0, copies)
                if namesByID[deckLimitID]?.contains(deck.name) != true {
                    namesByID[deckLimitID, default: []].append(deck.name)
                }
            }
        }
        var result: [String: CompetitiveRelevance] = [:]
        for (deckLimitID, copies) in requiredByID {
            result[deckLimitID] = CompetitiveRelevance(
                deckLimitID: deckLimitID,
                requiredCopies: copies,
                deckNames: (namesByID[deckLimitID] ?? []).sorted()
            )
        }
        return result
    }
}
