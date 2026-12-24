import Foundation
import PokeTrainerLabDomain

/// What the engine remembers between syncs: the opt-in flag, the last
/// successful sync, and per-record state. The per-record entries are what
/// make deletions and edits detectable for entities that carry no reliable
/// timestamp of their own (deck, profile): a record present in state but
/// absent locally was deleted here and becomes a tombstone; a payload hash
/// different from state was edited here since the last sync.
public struct UserDataSyncState: Codable, Sendable, Equatable {
    public struct Entry: Codable, Sendable, Equatable {
        public var updatedAt: Date
        public var payloadHash: String
        public var deletedAt: Date?

        public init(updatedAt: Date, payloadHash: String, deletedAt: Date? = nil) {
            self.updatedAt = updatedAt
            self.payloadHash = payloadHash
            self.deletedAt = deletedAt
        }
    }

    public var isEnabled: Bool
    public var lastSyncAt: Date?
    public var accountIdentity: String?
    /// Keyed by `SyncRecordEnvelope.id`.
    public var entries: [String: Entry]
    /// Kinds whose repository failed during a sync (corrupt archive,
    /// unreadable database, …). While a kind is suspect, records that
    /// are in `entries` but absent locally are protected instead of
    /// tombstoned: an archive that recovered to empty after corruption
    /// must not read as "the user deleted everything" and wipe the
    /// cloud copy. The engine clears a kind once it collects cleanly
    /// and every protected entry is accounted for again. Optional so
    /// state written before this field existed still decodes.
    public var suspectKinds: [SyncRecordKind]?

    public init(
        isEnabled: Bool = false,
        lastSyncAt: Date? = nil,
        entries: [String: Entry] = [:],
        suspectKinds: [SyncRecordKind]? = nil, accountIdentity: String? = nil
    ) {
        self.isEnabled = isEnabled
        self.lastSyncAt = lastSyncAt
        self.entries = entries
        self.suspectKinds = suspectKinds
        self.accountIdentity = accountIdentity
    }
}

public protocol UserDataSyncStateStore: Sendable {
    func load() -> UserDataSyncState
    /// Throws when the state could not be persisted. The engine
    /// surfaces that as a failed sync instead of claiming success:
    /// silently losing the opt-in flag or the per-record entries
    /// would corrupt every later merge decision.
    func save(_ state: UserDataSyncState) throws
}

public enum UserDataSyncStateStoreError: Error, Equatable {
    /// The bytes read back after writing do not match what was
    /// encoded, so the persisted state cannot be trusted.
    case writeVerificationFailed
}

/// UserDefaults-backed store. The state is small (one entry per user
/// record) and never leaves the device; only envelopes go to iCloud.
public struct UserDefaultsUserDataSyncStateStore: UserDataSyncStateStore {
    private static let key = "ptl.icloudSync.state.v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> UserDataSyncState {
        guard let data = defaults.data(forKey: Self.key),
              let state = try? JSONDecoder().decode(UserDataSyncState.self, from: data) else {
            return UserDataSyncState()
        }
        return state
    }

    public func save(_ state: UserDataSyncState) throws {
        let data = try JSONEncoder().encode(state)
        defaults.set(data, forKey: Self.key)
        // UserDefaults offers no throwing write; read-back is the
        // only verification available, and it catches the write being
        // dropped or replaced before the engine trusts it.
        guard defaults.data(forKey: Self.key) == data else {
            throw UserDataSyncStateStoreError.writeVerificationFailed
        }
    }
}

/// Typed clock so sync timestamps are deterministic in tests without
/// closure-parameterized logic.
public protocol UserDataSyncClock: Sendable {
    func now() -> Date
}

public struct SystemUserDataSyncClock: UserDataSyncClock {
    public init() {}
    public func now() -> Date { Date() }
}
