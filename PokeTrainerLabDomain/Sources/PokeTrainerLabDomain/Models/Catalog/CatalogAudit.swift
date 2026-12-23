import Foundation

/// Read-only, exportable report. References are not proof of network availability.
public enum CatalogArtworkStatus: String, Codable, Sendable, CaseIterable {
    case unchecked, missingReference, available, missing, invalidImage, inconclusive
}

public struct CatalogAuditAsset: Codable, Sendable, Hashable {
    public let language: String
    public let set: String
    public let id: String
    public let kind: String
    public let candidates: [URL]
    public var status: CatalogArtworkStatus
    public var matchedURL: URL?
}

public struct CatalogAuditSet: Codable, Sendable {
    public let language: String
    public let code: String
    public let expected: Int
    public let printings: Int
    public let variants: Int
}

public struct CatalogAuditReport: Codable, Sendable {
    public let schemaVersion: Int
    public let checkedAt: Date
    public let sets: [CatalogAuditSet]
    public let ownedRecords: Int
    public let ownedCopies: Int
    public var assets: [CatalogAuditAsset]

    public var counts: [CatalogArtworkStatus: Int] {
        Dictionary(grouping: assets, by: \.status).mapValues(\.count)
    }

    public init(cards: [CardSummary], sets: [CardSet], ownership: [CardOwnership]) {
        self.schemaVersion = 1
        self.checkedAt = Date()
        let groups = Dictionary(grouping: cards) { "\($0.language.identifier)|\($0.setCode.lowercased())" }
        self.sets = sets.map { set in
            let cards = groups["\(set.language.identifier)|\(set.code.lowercased())"] ?? []
            // Count physical collector positions independently of finish rows.
            let printings = Set(cards.map { card in
                let raw = card.collectorNumber.numerator.lowercased()
                return Int(raw).map(String.init) ?? raw
            }).count
            return CatalogAuditSet(language: set.language.identifier, code: set.code,
                expected: set.expectedCardCount, printings: printings, variants: cards.count)
        }.sorted { ($0.language, $0.code) < ($1.language, $1.code) }
        ownedRecords = ownership.count
        ownedCopies = Int.saturatedSum(ownership.map(\.copiesCount))
        var rows = cards.map { card in
            let candidates = card.images.frontCandidates
            return CatalogAuditAsset(language: card.language.identifier, set: card.setCode,
                id: card.id, kind: "card", candidates: candidates,
                status: candidates.isEmpty ? .missingReference : .unchecked)
        }
        rows += sets.map { set in
            let candidates = set.brandingURLCandidates
            return CatalogAuditAsset(language: set.language.identifier, set: set.code,
                id: set.id, kind: "branding", candidates: candidates,
                status: candidates.isEmpty ? .missingReference : .unchecked)
        }
        assets = rows.sorted { ($0.language, $0.set, $0.kind, $0.id) < ($1.language, $1.set, $1.kind, $1.id) }
    }

    /// Do not conflate forbidden, rate-limited or temporarily unavailable
    /// providers with a genuinely absent image. A fallback success wins.
    public static func artworkStatus(attempts: [CatalogArtworkStatus]) -> CatalogArtworkStatus {
        if attempts.contains(.available) { return .available }
        if attempts.contains(.inconclusive) || attempts.contains(.unchecked) { return .inconclusive }
        if attempts.contains(.invalidImage) { return .invalidImage }
        if !attempts.isEmpty && attempts.allSatisfy({ $0 == .missing }) { return .missing }
        return .missingReference
    }
}
