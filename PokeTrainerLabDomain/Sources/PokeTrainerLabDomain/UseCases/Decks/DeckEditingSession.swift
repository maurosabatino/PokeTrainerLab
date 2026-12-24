import Foundation

/// Value-type working copy shared across platform presentation layers.
/// No repository writes occur while editing or discarding a draft.
public struct DeckEditingSession: Sendable, Hashable {
    public let original: Deck
    public private(set) var draft: Deck

    public init(deck: Deck) {
        original = deck
        draft = deck
    }

    public var hasChanges: Bool { draft != original }

    @discardableResult
    public mutating func update(_ deck: Deck) -> Bool {
        guard deck.id == original.id else { return false }
        draft = deck
        return true
    }
}
