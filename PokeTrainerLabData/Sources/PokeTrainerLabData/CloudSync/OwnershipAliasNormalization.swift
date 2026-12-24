import Foundation
import PokeTrainerLabDomain

/// Catalog-proven one-way equivalence, never inferred from an ID suffix alone.
struct OwnershipAlias: Hashable, Sendable {
    let primaryID: String
    let language: String
}

enum OwnershipAliasNormalizationError: Error, LocalizedError {
    case ambiguousSnapshot, conflictingLocalCopies, invalidQuantity, primaryDeleted, batchTooLarge

    var errorDescription: String? {
        switch self {
        case .ambiguousSnapshot: return "Snapshot delle varianti non univoco. Nessuna modifica eseguita."
        case .conflictingLocalCopies: return "Le quantità locali e cloud non coincidono. Nessuna modifica eseguita."
        case .invalidQuantity: return "Quantità delle varianti non valida. Nessuna modifica eseguita."
        case .primaryDeleted: return "Una stampa già eliminata ha alias ancora attivi. Nessuna modifica eseguita."
        case .batchTooLarge: return "Normalizzazione troppo grande per una transazione atomica. Nessuna modifica eseguita."
        }
    }
}

/// Within one snapshot only, disjoint legacy counters are added by language.
/// Never add counters from different devices: those are alternative versions.
struct OwnershipAliasNormalization {
    let aliases: [String: OwnershipAlias]

    func projection(_ rows: [CardOwnership]) throws -> [CardOwnership] {
        let primaryLanguages = Dictionary(aliases.values.map { ($0.primaryID, $0.language) }, uniquingKeysWith: { first, _ in first })
        let groups = Dictionary(grouping: rows) { aliases[$0.id]?.primaryID ?? $0.id }
        return try groups.keys.sorted().compactMap { id in
            guard let group = groups[id], let first = group.first else { return nil }
            guard Set(group.map(\.id)).count == group.count else { throw OwnershipAliasNormalizationError.ambiguousSnapshot }
            guard let language = primaryLanguages[id] else { return first }
            var counts: [String: Int] = [:]
            for row in group where row.isOwned {
                let split = row.copiesByLanguage.isEmpty ? [language: row.copiesCount] : row.copiesByLanguage
                for (locale, amount) in split {
                    let (sum, overflow) = counts[locale, default: 0].addingReportingOverflow(amount)
                    guard !overflow, sum >= 0 else { throw OwnershipAliasNormalizationError.invalidQuantity }
                    counts[locale] = sum
                }
            }
            var total = 0
            for count in counts.values {
                let (sum, overflow) = total.addingReportingOverflow(count)
                guard !overflow else { throw OwnershipAliasNormalizationError.invalidQuantity }
                total = sum
            }
            return CardOwnership(variantID: id, copiesCount: total, copiesByLanguage: counts,
                                 updatedAt: group.compactMap(\.updatedAt).max())
        }
    }

    /// Atomic cloud repair is permitted only when local and remote agree on
    /// every affected canonical quantity, including the language split.
    /// A tombstone is used for each old ID, not a physical remote deletion.
    /// Re-running after a successful transaction is a no-op.
    func repair(remote: [SyncRecordEnvelope], local: [CardOwnership], now: Date) throws -> [SyncRecordEnvelope] {
        let ownership = remote.filter { $0.kind == .ownership }
        let grouped = Dictionary(grouping: ownership, by: \.recordID)
        guard grouped.values.allSatisfy({ $0.count == 1 }) else { throw OwnershipAliasNormalizationError.ambiguousSnapshot }
        let records = grouped.compactMapValues(\.first)
        let liveAliases = ownership.filter { !$0.isTombstone && aliases[$0.recordID] != nil }
        guard !liveAliases.isEmpty else { return [] }
        let affected = Set(liveAliases.compactMap { aliases[$0.recordID]?.primaryID })
        for id in affected where records[id]?.isTombstone == true { throw OwnershipAliasNormalizationError.primaryDeleted }
        let live = try ownership.filter { !$0.isTombstone }.map { envelope in
            guard case .valid(let validated) = SyncEnvelopeMapper.validated(envelope, now: now) else {
                throw OwnershipAliasNormalizationError.ambiguousSnapshot
            }
            return try SyncEnvelopeMapper.ownership(from: validated)
        }
        let cloud = try projection(live).dictionaryByVariantID()
        let device = try projection(local).dictionaryByVariantID()
        var repairs: [SyncRecordEnvelope] = []
        for id in affected.sorted() {
            guard let expected = cloud[id], let actual = device[id], expected.isOwned,
                  expected.copiesCount == actual.copiesCount, expected.copiesByLanguage == actual.copiesByLanguage else {
                throw OwnershipAliasNormalizationError.conflictingLocalCopies
            }
            // A representation change is not a new edit of the quantity.
            // Preserve the most recent actual source timestamp so a newer
            // edit on another device can win the next ordinary sync.
            let primary = try SyncEnvelopeMapper.envelope(ownership: expected, updatedAt: expected.updatedAt ?? now)
            guard case .valid = SyncEnvelopeMapper.validated(primary, now: now) else {
                throw OwnershipAliasNormalizationError.invalidQuantity
            }
            repairs.append(primary)
        }
        repairs += liveAliases.map {
            SyncRecordEnvelope(kind: .ownership, recordID: $0.recordID, updatedAt: now, deletedAt: now, payload: Data())
        }
        guard repairs.count <= 400 else { throw OwnershipAliasNormalizationError.batchTooLarge }
        return repairs.sorted { $0.id < $1.id }
    }
}
