import Foundation
import PokeTrainerLabDomain

/// Abstraction for an eventual iCloud sync layer. Today the package ships only
/// a no-op implementation — callers receive the stub by default and can swap in
/// a real provider once available without touching package APIs.
///
/// Only user-private state (ownership) needs cloud sync — catalogue data is
/// public and can always be re-fetched from upstream sources.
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
