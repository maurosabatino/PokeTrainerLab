import Foundation

/// Pre-computed totals about an expansion (slots and variants). Cached because
/// recomputing requires loading the whole set's card list.
public struct ExpansionComputedMetadata: Sendable, Hashable, Codable {
    public let setID: CardSet.ID
    public let setHash: String
    public let regularSlotsCount: Int
    public let masterVariantsCount: Int
    public let releaseDate: Date?
    public let computedAt: Date

    public init(
        setID: CardSet.ID,
        setHash: String,
        regularSlotsCount: Int,
        masterVariantsCount: Int,
        releaseDate: Date? = nil,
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

public struct ExpansionOwnershipSummary: Sendable, Hashable, Codable {
    public let setID: CardSet.ID
    public let ownedRegularSlotsCount: Int
    public let totalRegularSlotsCount: Int
    public let ownedMasterVariantsCount: Int
    public let totalMasterVariantsCount: Int

    public init(
        setID: CardSet.ID,
        ownedRegularSlotsCount: Int,
        totalRegularSlotsCount: Int,
        ownedMasterVariantsCount: Int,
        totalMasterVariantsCount: Int
    ) {
        self.setID = setID
        self.ownedRegularSlotsCount = ownedRegularSlotsCount
        self.totalRegularSlotsCount = totalRegularSlotsCount
        self.ownedMasterVariantsCount = ownedMasterVariantsCount
        self.totalMasterVariantsCount = totalMasterVariantsCount
    }

    public var regularCompletionRatio: Double {
        guard totalRegularSlotsCount > 0 else { return 0 }
        return Double(ownedRegularSlotsCount) / Double(totalRegularSlotsCount)
    }

    public var masterCompletionRatio: Double {
        guard totalMasterVariantsCount > 0 else { return 0 }
        return Double(ownedMasterVariantsCount) / Double(totalMasterVariantsCount)
    }
}

public struct ExpansionMetadataPreloadFailure: Sendable, Hashable, Codable {
    public let setID: CardSet.ID
    public let setCode: String
    public let message: String

    public init(setID: CardSet.ID, setCode: String, message: String) {
        self.setID = setID
        self.setCode = setCode
        self.message = message
    }
}

public struct ExpansionMetadataPreloadResult: Sendable, Hashable, Codable {
    public let metadata: [ExpansionComputedMetadata]
    public let failures: [ExpansionMetadataPreloadFailure]

    public init(metadata: [ExpansionComputedMetadata], failures: [ExpansionMetadataPreloadFailure]) {
        self.metadata = metadata
        self.failures = failures
    }
}
