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
    /// Per-language copy counts keyed by `CardLanguage.identifier`.
    /// Empty means legacy/unspecified: the whole `copiesCount` is
    /// attributed to the catalog language by readers. When non-empty
    /// its sum is the total, so deck gap analysis counts any language.
    public var copiesByLanguage: [String: Int]
    public var updatedAt: Date?

    public var id: String { variantID }
    public var isOwned: Bool { copiesCount > 0 }

    public init(
        variantID: String, copiesCount: Int = 0,
        copiesByLanguage: [String: Int] = [:], updatedAt: Date? = nil
    ) {
        self.variantID = variantID
        self.copiesByLanguage = copiesByLanguage.filter { $0.value > 0 }
        self.copiesCount = self.copiesByLanguage.isEmpty
            ? max(0, copiesCount)
            : self.copiesByLanguage.values.reduce(0, +)
        self.updatedAt = updatedAt
    }

    public func copies(in language: CardLanguage, catalogLanguage: CardLanguage) -> Int {
        if copiesByLanguage.isEmpty {
            return language == catalogLanguage ? copiesCount : 0
        }
        return copiesByLanguage[language.identifier] ?? 0
    }

    /// Deck availability counts only copies from the international printing catalog.
    public func internationalDeckCopies(catalogLanguage: CardLanguage) -> Int {
        guard catalogLanguage.isInternationalDeckLanguage else { return 0 }
        if copiesByLanguage.isEmpty { return copiesCount }
        return Int.saturatedSum(copiesByLanguage.compactMap { key, count in
            CardLanguage(identifier: key).isInternationalDeckLanguage ? max(0, count) : nil
        })
    }

    /// Returns a copy with `delta` applied to one language. Legacy
    /// unspecified copies are first attributed to the catalog
    /// language, so existing counts keep their meaning (migration).
    public func applying(delta: Int, language: CardLanguage, catalogLanguage: CardLanguage) -> CardOwnership {
        var map = copiesByLanguage
        if map.isEmpty, copiesCount > 0 {
            map[catalogLanguage.identifier] = copiesCount
        }
        map[language.identifier] = max(0, (map[language.identifier] ?? 0) + delta)
        return CardOwnership(
            variantID: variantID, copiesByLanguage: map, updatedAt: updatedAt
        )
    }

    /// Idempotent merge (import): per-language maximum, legacy
    /// unspecified treated as catalog language.
    public func mergedMax(with other: CardOwnership, catalogLanguage: CardLanguage) -> CardOwnership {
        func normalized(_ row: CardOwnership) -> [String: Int] {
            row.copiesByLanguage.isEmpty && row.copiesCount > 0
                ? [catalogLanguage.identifier: row.copiesCount]
                : row.copiesByLanguage
        }
        var map = normalized(self)
        for (key, value) in normalized(other) {
            map[key] = max(map[key] ?? 0, value)
        }
        return CardOwnership(variantID: variantID, copiesByLanguage: map, updatedAt: updatedAt)
    }

    private enum CodingKeys: String, CodingKey {
        case variantID
        case copiesCount
        case copiesByLanguage
        case updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        variantID = try container.decode(String.self, forKey: .variantID)
        copiesCount = max(0, try container.decode(Int.self, forKey: .copiesCount))
        // Optional so backups written before schema v2 still decode.
        copiesByLanguage = (try container.decodeIfPresent(
            [String: Int].self, forKey: .copiesByLanguage
        ) ?? [:]).filter { $0.value > 0 }
        if !copiesByLanguage.isEmpty {
            copiesCount = copiesByLanguage.values.reduce(0, +)
        }
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(variantID, forKey: .variantID)
        try container.encode(copiesCount, forKey: .copiesCount)
        if !copiesByLanguage.isEmpty {
            try container.encode(copiesByLanguage, forKey: .copiesByLanguage)
        }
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
