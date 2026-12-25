import Foundation

/// Kinds of user-private records iCloud sync moves.
/// Catalog data is deliberately absent: it is public and re-fetchable.
/// The competition backup is not a kind of its own: its contents sync as
/// `match`, `matchupAssessment` and `deckVariant` records.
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
/// `updatedAt` is the record's last-write timestamp. Ownership carries a real
/// per-row timestamp since GRDB schema v2 (`card_ownership.updated_at`);
/// entities without one (deck, profile) get an effective timestamp from the
/// sync engine's last-synced state, never an invented entity field.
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

/// Why sync cannot run right now. Typed so the UI localizes the reason
/// instead of showing a raw provider error string.
public enum UserDataSyncUnavailableReason: String, Sendable, Hashable, Codable {
    /// No iCloud account is signed in on this device.
    case noAccount
    /// iCloud is restricted (parental controls / MDM).
    case restricted
    /// The CloudKit container or entitlement is not usable from this build.
    case containerUnavailable
    /// The account state could not be determined (offline, transient).
    case accountUnknown
}

public enum UserDataSyncAvailability: Sendable, Hashable {
    case available
    /// No entitlements / no account. The app must say sync is off instead
    /// of pretending data is backed up.
    case unavailable(reason: UserDataSyncUnavailableReason)
}

/// Boundary the CloudKit provider implements. The engine only touches the
/// provider after the user opted in; nothing is uploaded before that.
public protocol UserDataSyncReadProvider: Sendable {
    func availability() async -> UserDataSyncAvailability
    func pull(since: Date?) async throws -> [SyncRecordEnvelope]
}

/// The read-only bootstrap receives only the parent capability. It cannot
/// upload even accidentally and does not create sync state/tombstones.
public protocol UserDataSyncProvider: UserDataSyncReadProvider {
    /// Account binding is local to the sync state, not published in the cloud.
    func accountIdentity() async throws -> String?
    /// Conditional update against the raw snapshot used for conflict resolution.
    func push(_ records: [SyncRecordEnvelope], expected: [SyncRecordEnvelope], account: String?) async throws
}

public extension UserDataSyncProvider {
    func accountIdentity() async throws -> String? { nil }
}

/// Honest sync state for Settings: off, unavailable with a reason, idle with
/// the last successful sync, running, or failed with a message.
public enum UserDataSyncStatus: Sendable, Hashable {
    case off
    case unavailable(reason: UserDataSyncUnavailableReason)
    case idle(lastSyncAt: Date?)
    case syncing
    case failed(message: String)
}

/// Opt-in user-data sync engine. `setEnabled(true)` is the only path that
/// starts uploading; disabling stops future syncs and deletes nothing,
/// locally or in iCloud.
public protocol UserDataSyncEngine: Sendable {
    func status() async -> UserDataSyncStatus
    func isEnabled() async -> Bool
    /// Opaque local account binding for an incremental change probe only.
    func boundAccountIdentity() async -> String?
    func setEnabled(_ enabled: Bool) async -> UserDataSyncStatus
    func syncNow() async -> UserDataSyncStatus
}

public extension UserDataSyncEngine {
    func boundAccountIdentity() async -> String? { nil }

    func isEnabled() async -> Bool {
        switch await status() {
        case .idle, .syncing, .failed: true
        case .off, .unavailable: false
        }
    }
}

/// Deterministic last-writer-wins merge for sync envelopes.
///
/// Rules, in order: newer `updatedAt` wins; on a tie a tombstone beats a
/// live record (a deletion must not resurrect); on a full tie the payload
/// bytes decide lexicographically so every device converges to the same
/// winner without coordination.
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
