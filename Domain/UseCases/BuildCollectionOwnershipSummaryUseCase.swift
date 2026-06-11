import Foundation

struct BuildCollectionOwnershipSummaryUseCase {
    func execute(
        ownerships: [CardOwnership]
    ) -> CollectionOwnershipSummary {
        let ownedOwnerships = ownerships.filter(\.isOwned)

        return CollectionOwnershipSummary(
            ownedVariantsCount: ownedOwnerships.count,
            totalOwnedCopiesCount: ownedOwnerships.reduce(0) { partialResult, ownership in
                partialResult + ownership.copiesCount
            }
        )
    }
}
