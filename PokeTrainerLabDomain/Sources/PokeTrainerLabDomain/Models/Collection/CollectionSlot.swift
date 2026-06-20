import Foundation

/// Groups foil/non-foil variants of the same physical printing into a single
/// "slot" — the unit users perceive when browsing a set ("I want this card",
/// not "I want the holo, the reverse-holo and the etched variant individually").
public struct CollectionSlotIdentity: Sendable, Hashable, Codable {
    public let setCode: String
    public let collectorNumber: String
    public let functionalCardID: String

    public init(setCode: String, collectorNumber: String, functionalCardID: String) {
        self.setCode = setCode
        self.collectorNumber = collectorNumber
        self.functionalCardID = functionalCardID
    }

    public var rawValue: String {
        [setCode, collectorNumber, functionalCardID].joined(separator: "_")
    }
}

public struct CardCollectionSlot: Sendable, Hashable, Identifiable, Codable {
    public let identity: CollectionSlotIdentity
    public let representativeCard: PokemonCard
    public let variants: [PokemonCard]

    public init(identity: CollectionSlotIdentity, representativeCard: PokemonCard, variants: [PokemonCard]) {
        self.identity = identity
        self.representativeCard = representativeCard
        self.variants = variants
    }

    public var id: String { identity.rawValue }
    public var variantsCount: Int { variants.count }
    public var hasMultipleVariants: Bool { variants.count > 1 }
}

public struct CardCollectionSlotOwnershipSummary: Sendable, Hashable, Codable {
    public let slotID: String
    public let ownedVariantsCount: Int
    public let totalVariantsCount: Int
    public let totalOwnedCopiesCount: Int

    public init(slotID: String, ownedVariantsCount: Int, totalVariantsCount: Int, totalOwnedCopiesCount: Int) {
        self.slotID = slotID
        self.ownedVariantsCount = ownedVariantsCount
        self.totalVariantsCount = totalVariantsCount
        self.totalOwnedCopiesCount = totalOwnedCopiesCount
    }

    public var isOwned: Bool { ownedVariantsCount > 0 || totalOwnedCopiesCount > 0 }
}

public struct CollectionOwnershipSummary: Sendable, Hashable, Codable {
    public let ownedVariantsCount: Int
    public let totalOwnedCopiesCount: Int

    public init(ownedVariantsCount: Int, totalOwnedCopiesCount: Int) {
        self.ownedVariantsCount = ownedVariantsCount
        self.totalOwnedCopiesCount = totalOwnedCopiesCount
    }

    public var isEmpty: Bool {
        ownedVariantsCount == 0 && totalOwnedCopiesCount == 0
    }
}
