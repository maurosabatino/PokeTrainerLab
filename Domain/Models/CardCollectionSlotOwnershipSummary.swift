import Foundation

struct CardCollectionSlotOwnershipSummary: Hashable {
    let slotID: String
    let ownedVariantsCount: Int
    let totalVariantsCount: Int
    let totalOwnedCopiesCount: Int

    var isOwned: Bool {
        ownedVariantsCount > 0 || totalOwnedCopiesCount > 0
    }
}
