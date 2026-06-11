import Foundation

struct CollectionSetSummary: Identifiable, Hashable {
    let cardSet: CardSet
    let metadata: ExpansionComputedMetadata?
    let ownershipSummary: ExpansionOwnershipSummary?

    var id: String {
        cardSet.id
    }

    init(
        cardSet: CardSet,
        metadata: ExpansionComputedMetadata? = nil,
        ownershipSummary: ExpansionOwnershipSummary? = nil
    ) {
        self.cardSet = cardSet
        self.metadata = metadata
        self.ownershipSummary = ownershipSummary
    }
}
