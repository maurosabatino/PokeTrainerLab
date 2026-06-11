import Foundation

struct ExpansionComputedMetadata: Codable, Hashable {
    let setID: CardSet.ID
    let setHash: String
    let regularSlotsCount: Int
    let masterVariantsCount: Int
    let releaseDate: Date?
    let computedAt: Date

    init(
        setID: CardSet.ID,
        setHash: String,
        regularSlotsCount: Int,
        masterVariantsCount: Int,
        releaseDate: Date?,
        computedAt: Date = Date()
    ) {
        self.setID = setID
        self.setHash = setHash
        self.regularSlotsCount = regularSlotsCount
        self.masterVariantsCount = masterVariantsCount
        self.releaseDate = releaseDate
        self.computedAt = computedAt
    }
}
