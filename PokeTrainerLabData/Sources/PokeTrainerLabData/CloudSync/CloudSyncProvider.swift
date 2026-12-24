import Foundation
import PokeTrainerLabDomain

/// Legacy ownership-only sync boundary, kept for source compatibility.
/// Real sync goes through `UserDataSyncProvider` +
/// `UserDataSyncEngineImpl` (CloudKit, opt-in); see
/// `Docs/03 Architecture/iCloud Sync.md`.
public protocol CloudSyncProvider: Sendable {
    func pushOwnership(_ ownerships: [CardOwnership]) async throws
    func pullOwnership() async throws -> [CardOwnership]
    func isAvailable() async -> Bool
}

public struct NoOpCloudSyncProvider: CloudSyncProvider {
    public init() {}

    public func pushOwnership(_ ownerships: [CardOwnership]) async throws {
        // intentionally empty — see type doc
    }

    public func pullOwnership() async throws -> [CardOwnership] { [] }

    public func isAvailable() async -> Bool { false }
}

/// Provider that is never available and never uploads. Used where sync must
/// stay off (previews, tests) without touching CloudKit.
public struct NoOpUserDataSyncProvider: UserDataSyncProvider {
    public init() {}

    public func availability() async -> UserDataSyncAvailability {
        .unavailable(reason: .containerUnavailable)
    }

    public func push(_ records: [SyncRecordEnvelope], expected: [SyncRecordEnvelope], account: String?) async throws {}

    public func pull(since: Date?) async throws -> [SyncRecordEnvelope] { [] }
}
