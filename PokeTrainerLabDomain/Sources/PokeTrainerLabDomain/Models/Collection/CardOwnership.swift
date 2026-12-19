import Foundation

/// Ownership counter keyed on the physical-printing `variantID`. Counts clamp
/// to zero — incrementing below zero is silently coerced to keep call sites simple.
///
/// `updatedAt` is the last-write timestamp stamped by the persistence layer
/// (GRDB schema v2, `card_ownership.updated_at`). It is `nil` for values that
/// have not been persisted yet and for legacy payloads (backups written before
/// schema v2); sync treats `nil` as unknown age, i.e. older than any real edit.
public struct CardOwnership: Sendable, Hashable, Identifiable, Codable {
    public let variantID: String
    public var copiesCount: Int
    public var updatedAt: Date?

    public var id: String { variantID }
    public var isOwned: Bool { copiesCount > 0 }

    public init(variantID: String, copiesCount: Int = 0, updatedAt: Date? = nil) {
        self.variantID = variantID
        self.copiesCount = max(0, copiesCount)
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case variantID
        case copiesCount
        case updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        variantID = try container.decode(String.self, forKey: .variantID)
        copiesCount = max(0, try container.decode(Int.self, forKey: .copiesCount))
        // Optional so backups written before schema v2 still decode.
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(variantID, forKey: .variantID)
        try container.encode(copiesCount, forKey: .copiesCount)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
    }
}

public extension Array where Element == CardOwnership {
    func dictionaryByVariantID() -> [String: CardOwnership] {
        // Duplicated ownership rows (restore/sync merge) must not trap:
        // keep the row with more copies, newest timestamp as tie-break.
        Dictionary(map { ($0.variantID, $0) }, uniquingKeysWith: { current, candidate in
            if candidate.copiesCount != current.copiesCount {
                return candidate.copiesCount > current.copiesCount ? candidate : current
            }
            return (candidate.updatedAt ?? .distantPast) > (current.updatedAt ?? .distantPast)
                ? candidate : current
        })
    }
}
