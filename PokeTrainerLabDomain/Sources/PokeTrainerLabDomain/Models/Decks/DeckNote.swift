import Foundation

/// Free-form playbook text for a deck. Single note per deck — overwrites in
/// place when saved. Long-form notes (turn 1 opener, lock conditions, …) live
/// in `body`; `title` lets the UI render a short header in the deck detail.
public struct DeckNote: Sendable, Hashable, Identifiable, Codable {
    public let id: UUID
    public let deckID: Deck.ID
    public var title: String
    public var body: String
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        deckID: Deck.ID,
        title: String = "",
        body: String,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.deckID = deckID
        self.title = title
        self.body = body
        self.updatedAt = updatedAt
    }

    public var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
