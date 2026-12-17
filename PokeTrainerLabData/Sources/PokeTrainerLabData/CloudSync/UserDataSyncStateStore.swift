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
    /// Keyed by `SyncRecordEnvelope.id`.
    public var entries: [String: Entry]

    public init(isEnabled: Bool = false, lastSyncAt: Date? = nil, entries: [String: Entry] = [:]) {
        self.isEnabled = isEnabled
        self.lastSyncAt = lastSyncAt
        self.entries = entries
    }
}

public protocol UserDataSyncStateStore: Sendable {
    func load() -> UserDataSyncState
    func save(_ state: UserDataSyncState)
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

    public func save(_ state: UserDataSyncState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        defaults.set(data, forKey: Self.key)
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
