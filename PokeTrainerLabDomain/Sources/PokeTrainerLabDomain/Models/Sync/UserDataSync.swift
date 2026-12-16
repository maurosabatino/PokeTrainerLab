import Foundation

/// Kinds of user-private records a future iCloud sync would move.
/// Catalog data is deliberately absent: it is public and re-fetchable.
public enum SyncRecordKind: String, Sendable, Hashable, Codable, CaseIterable {
    case deck
    case deckVariant
    case deckNote
    case match
    case matchupAssessment
    case ownership
    case profile
}

/// One syncable record with the metadata conflict resolution needs.
///
/// `updatedAt` is the ownership timestamp sync requires: today
/// `card_ownership` has no `updated_at` column (schema v1), so a real
/// provider cannot be wired until the schema-v2 migration adds it and
/// every write path stamps it. See `Docs/03 Architecture/iCloud Sync.md`.
public struct SyncRecordEnvelope: Sendable, Hashable, Codable, Identifiable {
    public let kind: SyncRecordKind
    public let recordID: String
    public let updatedAt: Date
    /// Tombstone: set when the record was deleted, so deletions propagate
    /// instead of resurrecting from another device.
    public let deletedAt: Date?
    public let payload: Data

    public var id: String { "\(kind.rawValue):\(recordID)" }
    public var isTombstone: Bool { deletedAt != nil }

    public init(
        kind: SyncRecordKind,
        recordID: String,
        updatedAt: Date,
        deletedAt: Date? = nil,
        payload: Data
    ) {
        self.kind = kind
        self.recordID = recordID
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
        self.payload = payload
    }
}

public enum UserDataSyncAvailability: Sendable, Hashable {
    case available
    /// No entitlements / no account / provider not wired. The app must say
    /// sync is off instead of pretending data is backed up.
    case unavailable(reason: String)
}

/// Boundary a CloudKit (or other) provider would implement. Nothing in the
/// app conforms yet beyond the no-op in the Data package, and nothing is
/// uploaded anywhere until entitlements are verified on a Mac.
public protocol UserDataSyncProvider: Sendable {
    func availability() async -> UserDataSyncAvailability
    func push(_ records: [SyncRecordEnvelope]) async throws
    func pull(since: Date?) async throws -> [SyncRecordEnvelope]
}

/// Deterministic last-writer-wins merge for sync envelopes.
///
/// Rules, in order: newer `updatedAt` wins; on a tie a tombstone beats a
/// live record (a deletion must not resurrect); on a full tie the payload
/// bytes decide lexicographically so every device converges to the same
/// winner without coordination. This is a merge rule for a future
/// provider, not a claim that sync exists today.
public struct SyncConflictResolver: Sendable {
    public init() {}

    public func winner(local: SyncRecordEnvelope, remote: SyncRecordEnvelope) -> SyncRecordEnvelope {
        precondition(local.id == remote.id, "Sync conflict resolution requires the same record")
        if local.updatedAt != remote.updatedAt {
            return local.updatedAt > remote.updatedAt ? local : remote
        }
        if local.isTombstone != remote.isTombstone {
            return local.isTombstone ? local : remote
        }
        return local.payload.lexicographicallyPrecedes(remote.payload) ? remote : local
    }

    /// Merges two envelope sets by record id, sorted by id for stable output.
    public func merge(
        local: [SyncRecordEnvelope],
        remote: [SyncRecordEnvelope]
    ) -> [SyncRecordEnvelope] {
        var byID: [String: SyncRecordEnvelope] = [:]
        for record in local + remote {
            if let existing = byID[record.id] {
                byID[record.id] = winner(local: existing, remote: record)
            } else {
                byID[record.id] = record
            }
        }
        return byID.values.sorted { $0.id < $1.id }
    }
}
