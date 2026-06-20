import Foundation
import PokeTrainerLabDomain

public final class UserDefaultsSyncStateRepository: @unchecked Sendable, SyncStateRepository {
    private let defaults: UserDefaults
    private let key = "ptl.sync.completed.version"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isSyncCompleted: Bool { syncedVersion != nil }

    public var syncedVersion: Int? {
        let raw = defaults.integer(forKey: key)
        return raw > 0 ? raw : nil
    }

    public func markSyncCompleted(version: Int) {
        defaults.set(version, forKey: key)
    }

    public func resetSync() {
        defaults.removeObject(forKey: key)
    }
}
