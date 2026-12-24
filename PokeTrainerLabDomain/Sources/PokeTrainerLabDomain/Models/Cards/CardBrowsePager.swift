import Foundation

/// Stable visible-order snapshot. A finish is not a new browse page;
/// different collector positions and catalog languages are never merged.
public struct CardBrowsePager: Sendable {
    public struct Entry: Sendable, Hashable {
        public let id: String
        public let language: CardLanguage
        public init(id: String, language: CardLanguage) { self.id = id; self.language = language }
    }

    private struct Key: Hashable {
        let language: CardLanguage
        let set: String
        let number: String
        let functionalID: String
        let type: CardType
    }

    public let entries: [Entry]
    public let initialIndex: Int?

    public init(cards: [CardSummary], selectedID: String, language: CardLanguage) {
        var ordered: [Entry] = []
        var positions: [Key: Int] = [:]
        var selected: Int?
        for card in cards {
            let entry = Entry(id: card.id, language: card.language)
            let number = card.collectorNumber.numerator
            let key = Key(language: card.language, set: card.setCode,
                          number: number.isEmpty ? card.id : number,
                          functionalID: card.identity.functionalCardID, type: card.cardType)
            let position: Int
            if let existing = positions[key] {
                position = existing
            } else {
                position = ordered.count
                positions[key] = position
                ordered.append(entry)
            }
            if entry.id == selectedID && entry.language == language {
                selected = position
                ordered[position] = entry
            }
        }
        entries = ordered
        initialIndex = selected
    }

    public func adjacent(to index: Int, delta: Int) -> Int? {
        guard entries.indices.contains(index), delta == -1 || delta == 1 else { return nil }
        let next = index + delta
        return entries.indices.contains(next) ? next : nil
    }
}
