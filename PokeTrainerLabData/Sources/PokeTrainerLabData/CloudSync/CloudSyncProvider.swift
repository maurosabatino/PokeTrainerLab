import Foundation
import PokeTrainerLabDomain

/// Abstraction for an eventual iCloud sync layer.
///
/// This is **not** a working sync feature and is not wired into the app:
/// the only implementation is `NoOpCloudSyncProvider`, whose
/// `isAvailable()` is `false`. Until entitlements and a real provider are
/// explicitly approved, user-data safety is the manual backup/export in
/// Settings; nothing is uploaded anywhere by this type.
///
/// Only user-private state (ownership) would need cloud sync — catalogue
/// data is public and can always be re-fetched from upstream sources.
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
