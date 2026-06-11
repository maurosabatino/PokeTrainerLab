import Foundation

struct CollectionOwnershipSummary: Hashable {
    let ownedVariantsCount: Int
    let totalOwnedCopiesCount: Int

    var isEmpty: Bool {
        ownedVariantsCount == 0 && totalOwnedCopiesCount == 0
    }
}
