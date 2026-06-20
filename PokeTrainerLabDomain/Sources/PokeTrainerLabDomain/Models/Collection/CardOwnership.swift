import Foundation

/// Ownership counter keyed on the physical-printing `variantID`. Counts clamp
/// to zero — incrementing below zero is silently coerced to keep call sites simple.
public struct CardOwnership: Sendable, Hashable, Identifiable, Codable {
    public let variantID: String
    public var copiesCount: Int

    public var id: String { variantID }
    public var isOwned: Bool { copiesCount > 0 }

    public init(variantID: String, copiesCount: Int = 0) {
        self.variantID = variantID
        self.copiesCount = max(0, copiesCount)
    }
}

public extension Array where Element == CardOwnership {
    func dictionaryByVariantID() -> [String: CardOwnership] {
        Dictionary(uniqueKeysWithValues: map { ($0.variantID, $0) })
    }
}
