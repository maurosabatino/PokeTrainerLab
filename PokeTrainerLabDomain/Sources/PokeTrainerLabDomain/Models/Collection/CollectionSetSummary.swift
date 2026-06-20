import Foundation

/// Composition of a `CardSet` with the expansion-level pre-computed metadata
/// and (optionally) the user's ownership snapshot for that set. The single
/// value type Collection/Expansion views consume to render a set tile.
public struct CollectionSetSummary: Sendable, Hashable, Identifiable, Codable {
    public let cardSet: CardSet
    public let metadata: ExpansionComputedMetadata?
    public let ownershipSummary: ExpansionOwnershipSummary?

    public init(
        cardSet: CardSet,
        metadata: ExpansionComputedMetadata? = nil,
        ownershipSummary: ExpansionOwnershipSummary? = nil
    ) {
        self.cardSet = cardSet
        self.metadata = metadata
        self.ownershipSummary = ownershipSummary
    }

    public var id: String { cardSet.id }
}
