import Foundation

struct ExpansionOwnershipSummary: Hashable {
    let setID: CardSet.ID
    let ownedRegularSlotsCount: Int
    let totalRegularSlotsCount: Int
    let ownedMasterVariantsCount: Int
    let totalMasterVariantsCount: Int

    var regularCompletionRatio: Double {
        guard totalRegularSlotsCount > 0 else {
            return 0
        }

        return Double(ownedRegularSlotsCount) / Double(totalRegularSlotsCount)
    }

    var masterCompletionRatio: Double {
        guard totalMasterVariantsCount > 0 else {
            return 0
        }

        return Double(ownedMasterVariantsCount) / Double(totalMasterVariantsCount)
    }
}
